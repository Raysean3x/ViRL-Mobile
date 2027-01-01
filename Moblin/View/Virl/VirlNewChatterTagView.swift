import SwiftUI

struct VirlNewChatterTagView: View {
    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "hand.wave.fill")
            Text("New here")
        }
        .font(.system(size: 12, weight: .bold))
        .foregroundStyle(.black)
        .padding(.horizontal, 7)
        .padding(.vertical, 2)
        .background(Capsule().fill(.yellow))
        .padding(.vertical, 1)
    }
}
