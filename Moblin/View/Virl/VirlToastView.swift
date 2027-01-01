import SwiftUI

struct VirlToast: Equatable {
    enum Kind {
        case info
        case warning
        case error
    }

    let id: Int
    let kind: Kind
    let title: String
    let subTitle: String?
}

struct VirlToastView: View {
    @ObservedObject var toast: Toast

    private func image(kind: VirlToast.Kind) -> String {
        switch kind {
        case .info:
            "checkmark.circle.fill"
        case .warning:
            "exclamationmark.triangle.fill"
        case .error:
            "exclamationmark.circle.fill"
        }
    }

    private func color(kind: VirlToast.Kind) -> Color {
        switch kind {
        case .info:
            VirlTheme.accent
        case .warning:
            .yellow
        case .error:
            VirlTheme.bad
        }
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            if let current = toast.current {
                HStack(alignment: .top, spacing: 7) {
                    Image(systemName: image(kind: current.kind))
                        .font(.system(size: 13))
                        .foregroundStyle(color(kind: current.kind))
                    VStack(alignment: .leading, spacing: 1) {
                        Text(current.title)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(.white)
                            .lineLimit(2)
                        if let subTitle = current.subTitle, !subTitle.isEmpty {
                            Text(subTitle)
                                .font(.system(size: 13))
                                .foregroundStyle(VirlTheme.soft)
                                .lineLimit(3)
                        }
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(VirlTheme.background.opacity(0.88))
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .frame(maxWidth: 270, alignment: .leading)
                .padding(8)
                .contentShape(Rectangle())
                .onTapGesture {
                    toast.tapped()
                }
                .accessibilityElement(children: .combine)
                .transition(.move(edge: .top).combined(with: .opacity))
                .id(current.id)
            }
        }
        .animation(.easeOut(duration: 0.28), value: toast.current)
    }
}
