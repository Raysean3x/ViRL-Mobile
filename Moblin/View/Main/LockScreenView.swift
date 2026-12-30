import SwiftUI

private let unlockDuration = 0.8

struct LockScreenView: View {
    let model: Model
    @State private var pressing = false

    var body: some View {
        VStack {
            Spacer()
            HStack(spacing: 8) {
                Image(systemName: "lock.fill")
                Text("Hold to unlock")
            }
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(.white)
            .frame(minWidth: 200, minHeight: 56)
            .background(Capsule().fill(pressing ? VirlTheme.accentStrong : VirlTheme.tile))
            .overlay(Capsule().strokeBorder(VirlTheme.accent, lineWidth: 1))
            .scaleEffect(pressing ? 1.08 : 1)
            .animation(.easeOut(duration: unlockDuration), value: pressing)
            .contentShape(Capsule())
            .onLongPressGesture(minimumDuration: unlockDuration, maximumDistance: 60, perform: {
                model.toggleLockScreen()
            }, onPressingChanged: { pressing in
                self.pressing = pressing
            })
            .accessibilityAddTraits(.isButton)
            .accessibilityAction {
                model.toggleLockScreen()
            }
            .padding(.bottom, 24)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.black.opacity(0.35))
        .contentShape(Rectangle())
        .onTapGesture {}
    }
}
