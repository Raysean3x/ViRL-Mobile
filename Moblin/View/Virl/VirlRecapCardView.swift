import PhotosUI
import SwiftUI

private let cardWidth: CGFloat = 360

private func appName() -> String {
    Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? "ViRL Mobile"
}

private enum CardShape: CaseIterable {
    case post
    case story

    func height() -> CGFloat {
        switch self {
        case .post:
            450
        case .story:
            640
        }
    }

    func toString() -> String {
        switch self {
        case .post:
            String(localized: "Post")
        case .story:
            String(localized: "Story")
        }
    }
}

private struct CardStat: Identifiable {
    let id: String
    let value: String
}

private struct StatView: View {
    let stat: CardStat

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(stat.value)
                .font(.system(size: 25, weight: .bold, design: .rounded))
                .monospacedDigit()
            Text(stat.id)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.white.opacity(0.72))
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct RecapCard: View {
    let recap: LiveRecap
    let name: String
    let platforms: String
    let stats: [CardStat]
    let picture: UIImage?
    let shape: CardShape
    let colors: VirlThemeColors

    private func timeLive() -> String {
        let minutes = max(recap.seconds() / 60, 1)
        guard minutes >= 60 else {
            return String(localized: "\(minutes) min")
        }
        return minutes % 60 == 0
            ? String(localized: "\(minutes / 60)h")
            : String(localized: "\(minutes / 60)h \(minutes % 60)m")
    }

    @ViewBuilder
    private func backdrop() -> some View {
        if let picture {
            Image(uiImage: picture)
                .resizable()
                .scaledToFill()
                .frame(width: cardWidth, height: shape.height() * 0.68)
                .clipped()
                .frame(height: shape.height(), alignment: .top)
        } else {
            LinearGradient(colors: [colors.accentStrong, colors.background],
                           startPoint: .topTrailing,
                           endPoint: .center)
            VirlLogoView(height: shape.height() * 0.62)
                .opacity(0.13)
                .offset(x: cardWidth * 0.3, y: -shape.height() * 0.14)
        }
    }

    private func shade() -> some View {
        LinearGradient(stops: [
            .init(color: .black.opacity(0.35), location: 0),
            .init(color: .clear, location: 0.16),
            .init(color: .clear, location: shape == .post ? 0.24 : 0.36),
            .init(color: colors.background.opacity(0.86), location: shape == .post ? 0.52 : 0.61),
            .init(color: colors.background, location: shape == .post ? 0.66 : 0.68),
        ], startPoint: .top, endPoint: .bottom)
    }

    private func signature() -> some View {
        HStack(spacing: 10) {
            VirlLogoView(height: 30)
            VStack(alignment: .leading, spacing: 0) {
                Text("Streamed with")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.white.opacity(0.72))
                Text(appName())
                    .font(.system(size: 17, weight: .bold))
            }
            Spacer(minLength: 8)
            Text("Go live from anywhere")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(colors.accent)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .background(colors.card)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay {
            RoundedRectangle(cornerRadius: 16)
                .strokeBorder(colors.accent.opacity(0.3), lineWidth: 1)
        }
    }

    private func texts() -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(recap.start.formatted(date: .abbreviated, time: .omitted))
                Spacer()
                Text(platforms)
            }
            .font(.system(size: 12, weight: .semibold))
            .shadow(color: .black.opacity(0.6), radius: 3)
            Spacer(minLength: 0)
            if !name.isEmpty {
                Text("\(name) was live for")
                    .font(.system(size: 15, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            } else {
                Text("Live for")
                    .font(.system(size: 15, weight: .semibold))
            }
            Text(timeLive())
                .font(.system(size: 62, weight: .heavy, design: .rounded))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .padding(.bottom, 8)
            if !stats.isEmpty {
                HStack(alignment: .top, spacing: 10) {
                    ForEach(stats) { stat in
                        StatView(stat: stat)
                    }
                }
                .padding(.bottom, 18)
            }
            signature()
        }
        .padding(18)
        .foregroundStyle(.white)
    }

    var body: some View {
        ZStack {
            colors.background
            backdrop()
            shade()
            texts()
        }
        .frame(width: cardWidth, height: shape.height())
        .clipped()
        .environment(\.colorScheme, .dark)
    }
}

struct VirlRecapCardView: View {
    let model: Model
    let recap: LiveRecap
    @ObservedObject var virl: SettingsVirl
    @State private var shape: CardShape = .post
    @State private var picture: UIImage?
    @State private var hasOwnPicture = false
    @State private var pickedPicture: PhotosPickerItem?
    @State private var sharedCard: URL?

    private func stats() -> [CardStat] {
        var stats: [CardStat] = []
        if virl.recapViewers, recap.peakViewers > 0 {
            stats.append(CardStat(id: String(localized: "most viewers"),
                                  value: countFormatter.format(recap.peakViewers)))
        }
        if recap.chatters > 0 {
            stats.append(CardStat(id: String(localized: "chatters"),
                                  value: countFormatter.format(recap.chatters)))
        }
        if recap.messages > 0 {
            stats.append(CardStat(id: String(localized: "messages"),
                                  value: countFormatter.format(recap.messages)))
        }
        return stats
    }

    private func card() -> RecapCard {
        let accounts = model.virlState.accounts
        return RecapCard(recap: recap,
                         name: accounts.first?.name ?? "",
                         platforms: accounts.map { $0.platform.name() }.joined(separator: "  ·  "),
                         stats: stats(),
                         picture: picture,
                         shape: shape,
                         colors: model.virlTheme.colors())
    }

    private func share() {
        let renderer = ImageRenderer(content: card())
        renderer.scale = 3
        renderer.isOpaque = true
        let url = FileManager.default.temporaryDirectory.appending(component: "ViRL stream recap.png")
        guard let data = renderer.uiImage?.pngData(), (try? data.write(to: url)) != nil else {
            model.makeErrorToast(title: String(localized: "Couldn't make the card"))
            return
        }
        sharedCard = url
    }

    private func loadPickedPicture() {
        guard let pickedPicture else {
            return
        }
        Task { @MainActor in
            if let data = try? await pickedPicture.loadTransferable(type: Data.self),
               let image = UIImage(data: data)
            {
                withAnimation(.virlOpen) {
                    picture = image
                    hasOwnPicture = true
                }
            }
            self.pickedPicture = nil
        }
    }

    private func pictureButtons() -> some View {
        HStack(spacing: 8) {
            PhotosPicker(selection: $pickedPicture, matching: .images) {
                VirlTileLabel(title: String(localized: "Pick a picture"), image: "photo")
            }
            .buttonStyle(.plain)
            VirlTileButton(title: picture == nil
                ? String(localized: "From the stream")
                : String(localized: "No picture"),
                image: picture == nil ? "video" : "photo.badge.minus")
            {
                withAnimation(.virlOpen) {
                    picture = picture == nil ? model.recapPicture(recap: recap) : nil
                }
            }
        }
    }

    var body: some View {
        VirlPanelView(title: "Share your stream") {
            Picker("Shape", selection: $shape.animation(.virlOpen)) {
                ForEach(CardShape.allCases, id: \.self) {
                    Text($0.toString())
                }
            }
            .pickerStyle(.segmented)
            card()
                .clipShape(RoundedRectangle(cornerRadius: 18))
                .frame(maxWidth: .infinity)
            VirlTileButton(title: String(localized: "Share"),
                           image: "square.and.arrow.up",
                           isOn: true,
                           action: share)
            pictureButtons()
            VirlCardView {
                Toggle("Show viewers", isOn: $virl.recapViewers.animation(.virlOpen))
                    .font(.system(size: 14))
                    .foregroundStyle(.white)
            }
            Text("Check the picture for anything private before you share it.")
                .font(.system(size: 12))
                .foregroundStyle(VirlTheme.soft)
        }
        .onAppear {
            if !hasOwnPicture {
                picture = model.recapPicture(recap: recap)
            }
        }
        .onChange(of: pickedPicture) { _ in
            loadPickedPicture()
        }
        .sheet(isPresented: Binding(get: {
            sharedCard != nil
        }, set: { on in
            if !on {
                sharedCard = nil
            }
        })) {
            if let sharedCard {
                ShareSheetView(activityItems: [sharedCard])
                    .presentationDetents([.medium, .large])
            }
        }
    }
}
