import SwiftUI

private let maximumItems = 100
private let popupSeconds = 5.0

extension Animation {
    static let virlPop = Animation.spring(response: 0.42, dampingFraction: 0.64)
}

struct VirlActivityItem: Identifiable, Equatable {
    let id: Int
    let kind: SettingsVirlActivity
    let user: String
    let text: String
    let date: Date
}

@MainActor
class VirlActivityState: ObservableObject {
    @Published var items: [VirlActivityItem] = []
    @Published var missed = 0
    @Published var popup: VirlActivityItem?
    var nextId = 0
    let popupTimer = MainTimer()
}

@MainActor
class VirlMissedChats: ObservableObject {
    @Published var count = 0
}

extension Model {
    func addActivity(kind: SettingsVirlActivity, user: String, text: String, amount: Int) {
        showGlow(kind: kind, amount: amount)
        let item = VirlActivityItem(id: activity.nextId, kind: kind, user: user, text: text, date: Date())
        activity.nextId += 1
        withAnimation(.virlOpen) {
            if activity.items.count >= maximumItems {
                activity.items.removeFirst()
            }
            activity.items.append(item)
        }
        guard !isVirlFullscreenShowing() || !database.virl.fullscreenActivity else {
            return
        }
        withAnimation(.virlPop) {
            activity.missed += 1
        }
        if isVirlFullscreenShowing(), database.virl.activityPopups {
            showActivityPopup(item: item, amount: amount)
        }
    }

    func countMissedChat(post: ChatPost) {
        guard post.live, isVirlFullscreenShowing(), !database.virl.fullscreenChat else {
            return
        }
        missedChats.count += 1
    }

    func setFullscreenChat(on: Bool, isAlone: Bool) {
        database.virl.fullscreenChat = on
        guard on else {
            return
        }
        missedChats.count = 0
        if isAlone {
            database.virl.fullscreenActivity = false
        }
    }

    func setFullscreenActivity(on: Bool, isAlone: Bool) {
        database.virl.fullscreenActivity = on
        guard on else {
            return
        }
        seeActivity()
        if isAlone {
            database.virl.fullscreenChat = false
        }
    }

    func seeActivity() {
        activity.missed = 0
        activity.popupTimer.stop()
        activity.popup = nil
        closeGlow()
    }

    private func showActivityPopup(item: VirlActivityItem, amount: Int) {
        let seconds = GlowStrength(activity: item.kind, amount: amount)?.seconds ?? popupSeconds
        withAnimation(.virlPop) {
            activity.popup = item
        }
        activity.popupTimer.startSingleShot(timeout: seconds) { [weak self] in
            withAnimation(.virlOpen) {
                self?.activity.popup = nil
            }
        }
    }
}
