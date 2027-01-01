import SwiftUI

struct VirlTileLabel: View {
    @Environment(\.virlTheme) private var theme
    let title: String
    let image: String
    var status: String?
    var isOn = false
    var dot: Color?
    var fill: Color?
    var height: CGFloat = 64

    private func background() -> Color {
        if let fill {
            fill
        } else {
            isOn ? theme.colors().accentStrong : theme.colors().tile
        }
    }

    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: image)
                .font(.system(size: 18))
                .frame(height: 22)
            Text(title)
                .font(.system(size: 13, weight: .medium))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            if let status {
                Text(status)
                    .font(.system(size: 12))
                    .opacity(0.7)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 6)
        .frame(maxWidth: .infinity, minHeight: height, maxHeight: height)
        .background(background())
        .overlay(alignment: .topTrailing) {
            if let dot {
                Circle()
                    .fill(dot)
                    .frame(width: 8, height: 8)
                    .padding(8)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: VirlTheme.corner))
        .contentShape(Rectangle())
    }
}

struct VirlTileButton: View {
    let title: String
    let image: String
    var status: String?
    var isOn = false
    var dot: Color?
    var fill: Color?
    var height: CGFloat = 64
    let action: () -> Void

    var body: some View {
        Button {
            action()
        } label: {
            VirlTileLabel(title: title,
                          image: image,
                          status: status,
                          isOn: isOn,
                          dot: dot,
                          fill: fill,
                          height: height)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? [.isButton, .isSelected] : .isButton)
    }
}

struct VirlTileLink<Destination: View>: View {
    let title: String
    let image: String
    @ViewBuilder let destination: () -> Destination

    var body: some View {
        NavigationLink {
            destination()
                .virlPanel()
        } label: {
            VirlTileLabel(title: title, image: image)
        }
        .buttonStyle(.plain)
    }
}

struct VirlTileGrid<Content: View>: View {
    var columns = 3
    @ViewBuilder let content: () -> Content

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: columns), spacing: 8) {
            content()
        }
    }
}

struct VirlSectionView<Content: View>: View {
    @Environment(\.virlTheme) private var theme
    let title: LocalizedStringKey
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(theme.colors().soft)
                .padding(.leading, 2)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct VirlCardView<Content: View>: View {
    @Environment(\.virlTheme) private var theme
    @ViewBuilder let content: () -> Content

    var body: some View {
        content()
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(theme.colors().card)
            .clipShape(RoundedRectangle(cornerRadius: VirlTheme.corner))
    }
}

struct VirlPanelView<Content: View>: View {
    let title: LocalizedStringKey
    @ViewBuilder let content: () -> Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                content()
            }
            .padding(12)
        }
        .scrollIndicators(.hidden)
        .navigationTitle(title)
    }
}

private struct VirlPanelModifier: ViewModifier {
    @Environment(\.virlTheme) private var theme

    func body(content: Content) -> some View {
        content
            .navigationBarTitleDisplayMode(.inline)
            .scrollContentBackground(.hidden)
            .background(theme.colors().background.ignoresSafeArea())
            .toolbarBackground(theme.colors().background, for: .navigationBar)
    }
}

extension View {
    func virlPanel() -> some View {
        modifier(VirlPanelModifier())
    }
}
