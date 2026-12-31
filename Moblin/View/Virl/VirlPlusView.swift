import SwiftUI

private let privacyUrl = "https://github.com/Raysean3x/ViRL-Mobile/blob/main/docs/privacy-policy.md"
private let termsUrl = "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/"

private struct PlusLineView: View {
    let image: String
    let title: LocalizedStringKey

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: image)
                .foregroundStyle(VirlTheme.accent)
                .frame(width: 24)
            Text(title)
                .font(.system(size: 15))
            Spacer(minLength: 0)
        }
    }
}

private struct PlusPlanView: View {
    let model: Model
    let plan: VirlPlusPlan
    let busy: Bool

    private func price() -> String {
        plan.isYearly ? String(localized: "\(plan.price) a year") : String(localized: "\(plan.price) a month")
    }

    private func detail() -> String {
        if let trial = plan.trial {
            String(localized: "\(trial), then \(price())")
        } else {
            price()
        }
    }

    var body: some View {
        Button {
            model.buyPlus(plan: plan)
        } label: {
            VStack(spacing: 2) {
                Text(plan.isYearly ? "Get Plus yearly" : "Get Plus monthly")
                    .font(.system(size: 16, weight: .bold))
                Text(detail())
                    .font(.system(size: 13))
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(plan.isYearly ? VirlTheme.tile : VirlTheme.accentStrong)
            .clipShape(RoundedRectangle(cornerRadius: VirlTheme.corner))
        }
        .buttonStyle(.plain)
        .disabled(busy)
        .opacity(busy ? 0.6 : 1)
    }
}

struct VirlPlusView: View {
    let model: Model
    @ObservedObject var plus: VirlPlusState
    let reason: VirlPlusReason

    private func title() -> LocalizedStringKey {
        if plus.isActive {
            return "You have ViRL Plus"
        }
        return switch reason {
        case .about:
            "ViRL Plus"
        case .hours:
            "Your 5 free hours are used up"
        case .followMe:
            "Follow Me is part of Plus"
        case .gameMap:
            "The game map is part of Plus"
        case .steady:
            "Steady picture is part of Plus"
        case .devices:
            "Switching cameras is part of Plus"
        }
    }

    private func leftText() -> String {
        let left = plus.secondsLeft
        return String(localized: "\(left / 3600) h \(left % 3600 / 60) min of free away time left this month")
    }

    private func buy() -> some View {
        VStack(spacing: 10) {
            if plus.plans.isEmpty {
                Text("Plus can't be bought right now. Try again later.")
                    .font(.system(size: 13))
                    .foregroundStyle(VirlTheme.soft)
            }
            ForEach(plus.plans) { plan in
                PlusPlanView(model: model, plan: plan, busy: plus.busy)
            }
            if let errorMessage = plus.errorMessage {
                Text(errorMessage)
                    .font(.system(size: 13))
                    .foregroundStyle(VirlTheme.bad)
            }
            Text("""
            Renews by itself until you cancel. Cancel any time in your Apple account, at least a day \
            before it renews.
            """)
            .font(.system(size: 12))
            .foregroundStyle(VirlTheme.soft)
            .multilineTextAlignment(.center)
        }
    }

    private func links() -> some View {
        HStack(spacing: 18) {
            Button("Restore purchases") {
                model.restorePlus()
            }
            .disabled(plus.busy)
            if let url = URL(string: termsUrl) {
                Link("Terms", destination: url)
            }
            if let url = URL(string: privacyUrl) {
                Link("Privacy", destination: url)
            }
        }
        .font(.system(size: 13))
        .foregroundStyle(VirlTheme.accent)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                VirlLogoView(height: 44)
                Text(title())
                    .font(.system(size: 22, weight: .bold))
                    .multilineTextAlignment(.center)
                if !plus.isActive {
                    Text("Going live, chat and home Wi-Fi to your PC are always free.")
                        .font(.system(size: 14))
                        .foregroundStyle(VirlTheme.soft)
                        .multilineTextAlignment(.center)
                }
                VirlCardView {
                    VStack(spacing: 12) {
                        PlusLineView(image: "antenna.radiowaves.left.and.right",
                                     title: "Stream to your PC from anywhere, no limit")
                        PlusLineView(image: "rectangle.on.rectangle",
                                     title: "Switch between your phones and friends' cameras")
                        PlusLineView(image: "figure.walk", title: "Follow Me and hand signals")
                        PlusLineView(image: "map", title: "Game map")
                        PlusLineView(image: "camera.filters", title: "Steady colors and brightness")
                    }
                }
                if plus.isActive {
                    Button("Manage or cancel") {
                        model.managePlus()
                    }
                    .foregroundStyle(VirlTheme.accent)
                } else {
                    if reason != .hours {
                        Text(leftText())
                            .font(.system(size: 13, weight: .medium))
                    }
                    buy()
                }
                links()
                Button("Close") {
                    plus.reason = nil
                }
                .foregroundStyle(VirlTheme.soft)
            }
            .foregroundStyle(.white)
            .padding(24)
            .frame(maxWidth: 460)
            .frame(maxWidth: .infinity)
        }
        .background(VirlTheme.background)
    }
}

struct VirlPlusSheetModifier: ViewModifier {
    let model: Model
    @ObservedObject var plus: VirlPlusState

    func body(content: Content) -> some View {
        content
            .sheet(item: $plus.reason) { reason in
                VirlPlusView(model: model, plus: plus, reason: reason)
            }
    }
}

struct VirlPlusTileView: View {
    let model: Model

    var body: some View {
        if isVirlPlusOn {
            VirlTileButton(title: String(localized: "ViRL Plus"),
                           image: "star.fill",
                           status: nil,
                           isOn: false)
            {
                model.showPlus(reason: .about)
            }
        }
    }
}
