import SwiftUI

struct StreamViewLayout {
    let size: CGSize
    let offset: CGSize

    init(containerSize: CGSize, aspectRatio: CGFloat) {
        var size = CGSize(width: containerSize.width, height: containerSize.width / aspectRatio)
        if size.height > containerSize.height {
            size = CGSize(width: containerSize.height * aspectRatio, height: containerSize.height)
        }
        self.size = size
        offset = CGSize(width: (containerSize.width - size.width) / 2,
                        height: (containerSize.height - size.height) / 2)
    }
}
