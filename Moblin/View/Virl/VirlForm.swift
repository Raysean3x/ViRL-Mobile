import SwiftUI

struct Form<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        SwiftUI.Form {
            Group {
                content()
            }
            .listRowBackground(VirlTheme.tile)
            .listRowSeparatorTint(VirlTheme.line)
        }
        .textCase(nil)
        .scrollContentBackground(.hidden)
        .background(VirlTheme.background.ignoresSafeArea())
        .toolbarBackground(VirlTheme.background, for: .navigationBar)
    }
}
