import Combine
import StoreKit
import UIKit

#if VIRL_PLUS
let isVirlPlusOn = true
#else
let isVirlPlusOn = false
#endif

private let monthlyId = "com.raysean3x.virlmobile.plus.monthly"
private let yearlyId = "com.raysean3x.virlmobile.plus.yearly"
private let warnSecondsLeft = 30 * 60

enum VirlPlusReason: String, Identifiable {
    case about
    case hours
    case followMe
    case gameMap
    case steady
    case devices

    var id: String {
        rawValue
    }
}

struct VirlPlusPlan: Identifiable, Equatable {
    let id: String
    let price: String
    let isYearly: Bool
    let trial: String?
}

@MainActor
class VirlPlusState: ObservableObject {
    @Published var isActive = false
    @Published var plans: [VirlPlusPlan] = []
    @Published var reason: VirlPlusReason?
    @Published var busy = false
    @Published var errorMessage: String?
    @Published var secondsLeft = VirlPlusHours.freeSeconds
    var isUnlockedForStream = false
    var isLoaded = false
    var clock = VirlPlusClock()
    var warned = false
    fileprivate var products: [Product] = []
    fileprivate var updates: Task<Void, Never>?
}

private func trialText(product: Product) async -> String? {
    guard let subscription = product.subscription, let offer = subscription.introductoryOffer,
          offer.paymentMode == .freeTrial, await subscription.isEligibleForIntroOffer
    else {
        return nil
    }
    let count = offer.period.value
    return switch offer.period.unit {
    case .day:
        String(localized: "\(count) days free")
    case .week:
        String(localized: "\(count * 7) days free")
    case .month:
        String(localized: "\(count) months free")
    default:
        String(localized: "Free trial")
    }
}

extension Model {
    func setupPlus() {
        guard isVirlPlusOn else {
            return
        }
        updatePlusSecondsLeft()
        virlPlus.updates = Task { @MainActor [weak self] in
            for await update in Transaction.updates {
                if case let .verified(transaction) = update {
                    await transaction.finish()
                }
                await self?.updatePlusActive()
            }
        }
        Task { @MainActor in
            await updatePlusActive()
            await loadPlusPlans()
        }
    }

    func hasPlus() -> Bool {
        !isVirlPlusOn || !virlPlus.isLoaded || virlPlus.isActive || (isLive && virlPlus.isUnlockedForStream)
    }

    func allowPlus(reason: VirlPlusReason) -> Bool {
        guard !hasPlus() else {
            return true
        }
        showPlus(reason: reason)
        return false
    }

    func showPlus(reason: VirlPlusReason) {
        virlPlus.errorMessage = nil
        virlPlus.reason = reason
        if virlPlus.plans.isEmpty {
            Task { @MainActor in
                await loadPlusPlans()
            }
        }
    }

    func allowGoLive() -> Bool {
        guard !hasPlus(), isSendingToObs(), toolkit.state == .away else {
            return true
        }
        updatePlusSecondsLeft()
        guard virlPlus.secondsLeft == 0 else {
            return true
        }
        showPlus(reason: .hours)
        return false
    }

    func plusStreamStarted() {
        guard !virlPlus.isUnlockedForStream else {
            return
        }
        virlPlus.isUnlockedForStream = virlPlus.isActive
    }

    func updatePlusHours(now: ContinuousClock.Instant) {
        guard isVirlPlusOn else {
            return
        }
        guard isLive else {
            virlPlus.isUnlockedForStream = false
            virlPlus.warned = false
            _ = virlPlus.clock.tick(isCounting: false, now: now)
            return
        }
        plusStreamStarted()
        let isCounting = !hasPlus() && isSendingToObs() && isStreamConnected() && !media.isSendingHome()
        let seconds = virlPlus.clock.tick(isCounting: isCounting, now: now)
        guard seconds > 0 else {
            return
        }
        database.virl.plusHours.add(seconds: seconds, month: VirlPlusHours.month(of: .now))
        updatePlusSecondsLeft()
        if !virlPlus.warned, virlPlus.secondsLeft < warnSecondsLeft {
            virlPlus.warned = true
            makeToast(title: String(localized: "Your free away time is almost used up"),
                      subTitle: String(localized: "This stream keeps going until you end it."))
        }
    }

    private func updatePlusSecondsLeft() {
        let left = database.virl.plusHours.secondsLeft(month: VirlPlusHours.month(of: .now))
        if virlPlus.secondsLeft != left {
            virlPlus.secondsLeft = left
        }
    }

    private func updatePlusActive() async {
        var isActive = false
        for await entitlement in Transaction.currentEntitlements {
            if case let .verified(transaction) = entitlement,
               [monthlyId, yearlyId].contains(transaction.productID), transaction.revocationDate == nil
            {
                isActive = true
            }
        }
        virlPlus.isActive = isActive
        virlPlus.isLoaded = true
        if isActive {
            virlPlus.isUnlockedForStream = isLive
        } else if !hasPlus(), !isLive {
            turnOffPlusExtras()
        }
    }

    private func turnOffPlusExtras() {
        setFollowMe(on: false)
        if database.virl.gameMap.isOn {
            setGameMap(on: false)
        }
        if database.virl.steadyColors {
            setSteadyColors(on: false)
        }
        if database.virl.steadyBrightness {
            setSteadyBrightness(on: false)
        }
    }

    private func loadPlusPlans() async {
        guard let products = try? await Product.products(for: [monthlyId, yearlyId]) else {
            return
        }
        virlPlus.products = products.sorted { $0.price < $1.price }
        var plans: [VirlPlusPlan] = []
        for product in virlPlus.products {
            let trial = await trialText(product: product)
            plans.append(VirlPlusPlan(id: product.id,
                                      price: product.displayPrice,
                                      isYearly: product.id == yearlyId,
                                      trial: trial))
        }
        virlPlus.plans = plans
    }

    func buyPlus(plan: VirlPlusPlan) {
        guard !virlPlus.busy, let product = virlPlus.products.first(where: { $0.id == plan.id }) else {
            return
        }
        virlPlus.busy = true
        virlPlus.errorMessage = nil
        Task { @MainActor in
            do {
                switch try await product.purchase() {
                case let .success(.verified(transaction)):
                    await transaction.finish()
                    await updatePlusActive()
                    plusChanged()
                case .success:
                    virlPlus.errorMessage = String(localized: "Apple couldn't confirm the purchase.")
                case .pending:
                    virlPlus
                        .errorMessage = String(localized: "Waiting for approval. Plus turns on after that.")
                default:
                    break
                }
            } catch {
                virlPlus.errorMessage = error.localizedDescription
            }
            virlPlus.busy = false
        }
    }

    func restorePlus() {
        guard !virlPlus.busy else {
            return
        }
        virlPlus.busy = true
        virlPlus.errorMessage = nil
        Task { @MainActor in
            try? await AppStore.sync()
            await updatePlusActive()
            if virlPlus.isActive {
                plusChanged()
            } else {
                virlPlus.errorMessage = String(localized: "No Plus found on this Apple account.")
            }
            virlPlus.busy = false
        }
    }

    private func plusChanged() {
        guard virlPlus.isActive else {
            return
        }
        virlPlus.reason = nil
        makeToast(title: String(localized: "ViRL Plus is on. Thank you!"))
    }

    func managePlus() {
        guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first
        else {
            return
        }
        Task { @MainActor in
            try? await AppStore.showManageSubscriptions(in: scene)
        }
    }
}
