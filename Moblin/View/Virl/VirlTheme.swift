import SwiftUI

struct VirlThemeColors {
    let background: Color
    let card: Color
    let tile: Color
    let line: Color
    let soft: Color
    let accent: Color
    let accentStrong: Color
}

private func rgb(_ red: Double, _ green: Double, _ blue: Double) -> Color {
    Color(red: red / 255, green: green / 255, blue: blue / 255)
}

extension SettingsVirlTheme {
    func colors() -> VirlThemeColors {
        switch self {
        case .virl:
            VirlThemeColors(
                background: rgb(14, 13, 21),
                card: rgb(26, 24, 35),
                tile: rgb(42, 40, 55),
                line: rgb(55, 52, 71),
                soft: rgb(177, 174, 193),
                accent: rgb(182, 165, 253),
                accentStrong: rgb(97, 45, 192)
            )
        case .midnight:
            VirlThemeColors(
                background: rgb(0, 0, 0),
                card: rgb(14, 14, 18),
                tile: rgb(28, 28, 35),
                line: rgb(46, 46, 56),
                soft: rgb(170, 170, 182),
                accent: rgb(182, 165, 253),
                accentStrong: rgb(97, 45, 192)
            )
        case .ocean:
            VirlThemeColors(
                background: rgb(8, 14, 25),
                card: rgb(15, 26, 42),
                tile: rgb(27, 42, 64),
                line: rgb(40, 58, 84),
                soft: rgb(166, 182, 204),
                accent: rgb(125, 190, 255),
                accentStrong: rgb(23, 92, 190)
            )
        case .teal:
            VirlThemeColors(
                background: rgb(6, 17, 20),
                card: rgb(12, 29, 33),
                tile: rgb(23, 46, 51),
                line: rgb(35, 63, 69),
                soft: rgb(162, 187, 191),
                accent: rgb(94, 220, 220),
                accentStrong: rgb(8, 110, 122)
            )
        case .sunset:
            VirlThemeColors(
                background: rgb(22, 13, 11),
                card: rgb(37, 23, 19),
                tile: rgb(57, 38, 32),
                line: rgb(77, 53, 45),
                soft: rgb(201, 179, 171),
                accent: rgb(255, 172, 120),
                accentStrong: rgb(184, 72, 16)
            )
        case .pink:
            VirlThemeColors(
                background: rgb(22, 11, 19),
                card: rgb(36, 20, 32),
                tile: rgb(56, 34, 50),
                line: rgb(76, 48, 68),
                soft: rgb(201, 175, 192),
                accent: rgb(255, 160, 214),
                accentStrong: rgb(176, 34, 122)
            )
        }
    }
}

private struct VirlThemeKey: EnvironmentKey {
    static let defaultValue: SettingsVirlTheme = .virl
}

extension EnvironmentValues {
    var virlTheme: SettingsVirlTheme {
        get { self[VirlThemeKey.self] }
        set { self[VirlThemeKey.self] = newValue }
    }
}

enum VirlTheme {
    nonisolated(unsafe) static var colors = SettingsVirlTheme.virl.colors()
    static var background: Color {
        colors.background
    }

    static var card: Color {
        colors.card
    }

    static var tile: Color {
        colors.tile
    }

    static var line: Color {
        colors.line
    }

    static var soft: Color {
        colors.soft
    }

    static var accent: Color {
        colors.accent
    }

    static var accentStrong: Color {
        colors.accentStrong
    }

    static let good = Color(red: 0.435, green: 0.863, blue: 0.647)
    static let bad = Color(red: 1.0, green: 0.612, blue: 0.580)
    static let live = Color(red: 0.098, green: 0.478, blue: 0.294)
    static let stop = Color(red: 0.757, green: 0.176, blue: 0.200)
    static let waiting = Color(red: 0.557, green: 0.373, blue: 0.082)
    static let twitch = Color(red: 0.569, green: 0.275, blue: 1.0)
    static let corner = 12.0
}

struct VirlChipView<Content: View>: View {
    var isPlain = false
    @ViewBuilder let content: () -> Content

    var body: some View {
        content()
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, minHeight: 44, maxHeight: 44, alignment: .leading)
            .background(isPlain ? .clear : VirlTheme.card)
            .clipShape(RoundedRectangle(cornerRadius: VirlTheme.corner))
            .contentShape(Rectangle())
    }
}

struct VirlChipTextView: View {
    let title: LocalizedStringKey
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(.system(size: 12))
                .foregroundStyle(VirlTheme.soft)
            Text(value)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.white)
                .lineLimit(1)
                .truncationMode(.tail)
        }
    }
}
