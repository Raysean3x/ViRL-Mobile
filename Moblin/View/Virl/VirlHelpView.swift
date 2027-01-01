import SwiftUI

struct VirlHelpView<Content: View>: View {
    @Environment(\.virlTheme) private var theme
    @ViewBuilder let content: () -> Content
    @State private var isOpen = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                withAnimation(.virlOpen) {
                    isOpen.toggle()
                }
            } label: {
                Label(isOpen ? "Show less" : "Learn more", systemImage: "questionmark.circle")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(theme.colors().accent)
                    .frame(minHeight: 32)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if isOpen {
                content()
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
