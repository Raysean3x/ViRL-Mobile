import AVKit
import SwiftUI

private struct ClipPictureView: View {
    let clip: VirlClip
    @State private var picture: UIImage?

    private func load() async {
        guard clip.isReady else {
            return
        }
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: clip.url()))
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 400, height: 700)
        if let image = try? await generator.image(at: CMTime(seconds: 8, preferredTimescale: 600)).image {
            picture = UIImage(cgImage: image)
        }
    }

    var body: some View {
        VirlTheme.tile
            .aspectRatio(9 / 16, contentMode: .fit)
            .overlay {
                if let picture {
                    Image(uiImage: picture)
                        .resizable()
                        .scaledToFill()
                        .transition(.opacity)
                } else if clip.hasFailed() {
                    Image(systemName: "exclamationmark.triangle")
                        .foregroundStyle(VirlTheme.soft)
                } else {
                    ProgressView()
                }
            }
            .overlay(alignment: .bottomLeading) {
                Text(clip.date.formatted(date: .omitted, time: .shortened))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(6)
                    .shadow(color: .black, radius: 2)
            }
            .clipShape(RoundedRectangle(cornerRadius: VirlTheme.corner))
            .animation(.virlOpen, value: picture)
            .task(id: clip.isReady) {
                await load()
            }
    }
}

private struct ClipView: View {
    @Environment(\.dismiss) private var dismiss
    let model: Model
    let clip: VirlClip
    @State private var player: AVPlayer?
    @State private var presentingDelete = false

    var body: some View {
        VStack(spacing: 12) {
            VideoPlayer(player: player)
                .clipShape(RoundedRectangle(cornerRadius: VirlTheme.corner))
            HStack(spacing: 8) {
                ShareLink(item: clip.url()) {
                    VirlTileLabel(title: String(localized: "Share"),
                                  image: "square.and.arrow.up",
                                  isOn: true)
                }
                .buttonStyle(.plain)
                VirlTileButton(title: String(localized: "Save to Photos"), image: "photo.badge.plus") {
                    model.saveClipToPhotos(clip: clip)
                }
                VirlTileButton(title: String(localized: "Delete"), image: "trash") {
                    presentingDelete = true
                }
            }
        }
        .padding(12)
        .navigationTitle(clip.date.formatted(date: .abbreviated, time: .shortened))
        .confirmationDialog("Delete this clip?", isPresented: $presentingDelete) {
            Button("Delete", role: .destructive) {
                dismiss()
                model.deleteClip(clip: clip)
            }
        }
        .onAppear {
            player = AVPlayer(url: clip.url())
        }
        .onDisappear {
            player?.pause()
            player = nil
        }
    }
}

struct VirlClipsGridView: View {
    let model: Model
    let clips: [VirlClip]

    var body: some View {
        VirlTileGrid {
            ForEach(clips) { clip in
                if clip.isReady {
                    NavigationLink {
                        ClipView(model: model, clip: clip)
                            .virlPanel()
                    } label: {
                        ClipPictureView(clip: clip)
                    }
                    .buttonStyle(.plain)
                } else {
                    ClipPictureView(clip: clip)
                        .contextMenu {
                            Button("Delete", role: .destructive) {
                                model.deleteClip(clip: clip)
                            }
                        }
                }
            }
        }
    }
}

private struct ClipsSettingsView: View {
    let model: Model
    @ObservedObject var virl: SettingsVirl

    var body: some View {
        VirlCardView {
            VStack(spacing: 12) {
                Toggle("Make clips", isOn: Binding(get: {
                    virl.clips
                }, set: { on in
                    withAnimation(.virlOpen) {
                        model.setVirlClips(on: on)
                    }
                }))
                if virl.clips {
                    HStack {
                        Text("Shape")
                        Spacer(minLength: 0)
                        Picker("Shape", selection: $virl.clipShape) {
                            ForEach(SettingsVirlClipShape.allCases, id: \.self) {
                                Text($0.toString())
                            }
                        }
                        .labelsHidden()
                    }
                    Toggle("Save them to Photos too", isOn: $virl.clipsToPhotos)
                        .onChange(of: virl.clipsToPhotos) { on in
                            if on {
                                model.checkPhotoLibraryAuthorization()
                            }
                        }
                }
            }
            .font(.system(size: 14))
            .foregroundStyle(.white)
        }
        Text("""
        Show the peace sign or mark a moment while you're live, and the last 20 seconds or so become a \
        clip. Tall clips follow your face and fit TikTok, Shorts and Reels. They're made after your \
        stream, so keep the app open for a minute. Uses a bit more battery while you're live.
        """)
        .font(.system(size: 12))
        .foregroundStyle(VirlTheme.soft)
    }
}

struct VirlClipsView: View {
    let model: Model
    @ObservedObject var clips: VirlClips

    var body: some View {
        VirlPanelView(title: "Clips") {
            ClipsSettingsView(model: model, virl: model.database.virl)
            if !clips.clips.isEmpty {
                VirlClipsGridView(model: model, clips: clips.clips)
            }
        }
        .onAppear {
            model.makeClips()
        }
    }
}

struct VirlClipsSheetModifier: ViewModifier {
    let model: Model
    @ObservedObject var clips: VirlClips

    func body(content: Content) -> some View {
        content
            .sheet(isPresented: $clips.presenting) {
                NavigationStack {
                    VirlClipsView(model: model, clips: clips)
                        .virlPanel()
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button("Close") {
                                    clips.presenting = false
                                }
                            }
                        }
                }
            }
    }
}
