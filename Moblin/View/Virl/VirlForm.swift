import SwiftUI

struct Form<Content: View>: View {
    @Environment(\.virlTheme) private var theme
    @ViewBuilder let content: () -> Content

    var body: some View {
        SwiftUI.Form {
            Group {
                content()
            }
            .listRowBackground(theme.colors().tile)
            .listRowSeparatorTint(theme.colors().line)
        }
        .textCase(nil)
        .environment(\.defaultMinListRowHeight, 50)
        .scrollContentBackground(.hidden)
        .background(theme.colors().background.ignoresSafeArea())
        .toolbarBackground(theme.colors().background, for: .navigationBar)
    }
}
