import SwiftUI

private struct ThemeCardView: View {
    let theme: SettingsVirlTheme
    let isSelected: Bool

    var body: some View {
        let colors = theme.colors()
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                VirlLogoView(height: 14)
                Spacer(minLength: 0)
                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 16))
                        .foregroundStyle(colors.accent)
                }
            }
            .frame(height: 18)
            HStack(spacing: 5) {
                RoundedRectangle(cornerRadius: 5)
                    .fill(colors.tile)
                RoundedRectangle(cornerRadius: 5)
                    .fill(colors.accentStrong)
                RoundedRectangle(cornerRadius: 5)
                    .fill(colors.tile)
            }
            .frame(height: 22)
            Text(theme.toString())
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.white)
                .lineLimit(1)
        }
        .padding(10)
        .background(colors.background)
        .clipShape(RoundedRectangle(cornerRadius: VirlTheme.corner))
        .overlay {
            RoundedRectangle(cornerRadius: VirlTheme.corner)
                .strokeBorder(isSelected ? colors.accent : colors.line, lineWidth: isSelected ? 2 : 1)
        }
        .contentShape(Rectangle())
    }
}

private struct AppIconView: View {
    @Environment(\.virlTheme) private var theme
    let icon: VirlAppIcon
    let isSelected: Bool

    var body: some View {
        VStack(spacing: 6) {
            Image(icon.previewName())
                .resizable()
                .frame(width: 56, height: 56)
                .clipShape(RoundedRectangle(cornerRadius: 13))
                .padding(3)
                .overlay {
                    RoundedRectangle(cornerRadius: 16)
                        .strokeBorder(isSelected ? theme.colors().accent : .clear, lineWidth: 2)
                }
            Text(icon.toString())
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(isSelected ? .white : theme.colors().soft)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
    }
}

struct VirlLookView: View {
    @EnvironmentObject var model: Model
    @State private var icon = VirlAppIcon(alternateName: UIApplication.shared.alternateIconName)

    private func themes() -> some View {
        VirlTileGrid(columns: 2) {
            ForEach(SettingsVirlTheme.allCases, id: \.self) { theme in
                Button {
                    model.setVirlTheme(theme: theme)
                } label: {
                    ThemeCardView(theme: theme, isSelected: theme == model.virlTheme)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(theme == model.virlTheme ? [.isButton, .isSelected] : .isButton)
            }
        }
    }

    private func icons() -> some View {
        VirlTileGrid(columns: 4) {
            ForEach(VirlAppIcon.allCases, id: \.self) { choice in
                Button {
                    model.setVirlAppIcon(icon: choice) {
                        icon = VirlAppIcon(alternateName: UIApplication.shared.alternateIconName)
                    }
                } label: {
                    AppIconView(icon: choice, isSelected: choice == icon)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(choice == icon ? [.isButton, .isSelected] : .isButton)
            }
        }
    }

    var body: some View {
        VirlPanelView(title: "Look") {
            VirlSectionView(title: "Theme") {
                themes()
            }
            if UIApplication.shared.supportsAlternateIcons, !isMac() {
                VirlSectionView(title: "Icon on your Home Screen") {
                    icons()
                }
            }
        }
    }
}
