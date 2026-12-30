import SwiftUI

enum VirlTheme {
    static let background = Color(red: 0.055, green: 0.051, blue: 0.082)
    static let card = Color(red: 0.102, green: 0.094, blue: 0.137)
    static let tile = Color(red: 0.165, green: 0.157, blue: 0.216)
    static let line = Color(red: 0.216, green: 0.204, blue: 0.278)
    static let soft = Color(red: 0.694, green: 0.682, blue: 0.757)
    static let accent = Color(red: 0.714, green: 0.647, blue: 0.992)
    static let accentStrong = Color(red: 0.380, green: 0.176, blue: 0.753)
    static let good = Color(red: 0.435, green: 0.863, blue: 0.647)
    static let bad = Color(red: 1.0, green: 0.612, blue: 0.580)
    static let live = Color(red: 0.098, green: 0.478, blue: 0.294)
    static let stop = Color(red: 0.757, green: 0.176, blue: 0.200)
    static let waiting = Color(red: 0.557, green: 0.373, blue: 0.082)
    static let twitch = Color(red: 0.569, green: 0.275, blue: 1.0)
    static let corner = 12.0
}

struct VirlChipView<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        content()
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, minHeight: 44, maxHeight: 44, alignment: .leading)
            .background(VirlTheme.card)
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
                .font(.system(size: 10))
                .foregroundStyle(VirlTheme.soft)
            Text(value)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.white)
                .lineLimit(1)
                .truncationMode(.tail)
        }
    }
}
