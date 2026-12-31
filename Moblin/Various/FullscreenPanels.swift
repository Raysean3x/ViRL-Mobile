import Foundation

private let largestWidth: CGFloat = 300
private let largestHeight: CGFloat = 300
private let smallestHeight: CGFloat = 90
private let enoughRoomBelow: CGFloat = 170

struct FullscreenPanels: Equatable {
    let width: CGFloat
    let height: CGFloat
    let bottom: CGFloat
    let areSideBySide: Bool

    init(area: CGSize, video: CGSize, isPortrait: Bool) {
        let below = area.height - video.height
        if isPortrait, below > enoughRoomBelow {
            width = area.width / 2
            height = below - 10
            bottom = 0
            areSideBySide = true
        } else if isPortrait {
            width = min(area.width * 0.72, largestWidth)
            height = max(min(area.height * 0.42, largestHeight), smallestHeight)
            bottom = 52
            areSideBySide = false
        } else {
            let beside = (area.width - video.width) / 2
            width = min(max(area.width * 0.34, beside + 90), largestWidth)
            height = max(min(area.height - 60, largestHeight), smallestHeight)
            bottom = 46
            areSideBySide = true
        }
    }
}
