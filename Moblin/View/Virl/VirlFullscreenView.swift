import SwiftUI

struct VirlFullscreenButtonView: View {
    let model: Model
    let isOn: Bool
    var big = false

    private func size() -> CGFloat {
        big ? 38 : 26
    }

    var body: some View {
        Button {
            model.setVirlFullscreen(on: !isOn)
        } label: {
            Image(systemName: isOn
                ? "arrow.down.right.and.arrow.up.left"
                : "arrow.up.left.and.arrow.down.right")
                .font(.system(size: big ? 15 : 11, weight: .semibold))
                .foregroundStyle(.white.opacity(0.9))
                .frame(width: size() + 10, height: size())
                .background(Capsule().fill(.black.opacity(0.35)))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isOn ? "Leave full screen" : "Full screen")
    }
}

struct VirlFullscreenBarView: View {
    let model: Model
    let isPortrait: Bool

    private func infoRow() -> some View {
        HStack(spacing: 8) {
            VirlInfoRowView(state: model.virlState,
                            night: model.virlNight,
                            status: model.statusTopLeft,
                            uptime: model.streamUptime,
                            recording: model.recording)
            Spacer(minLength: 0)
            VirlFullscreenButtonView(model: model, isOn: true)
        }
        .frame(height: 30)
    }

    private func tabBar() -> some View {
        VirlTabBarView(model: model, selected: nil) { tab in
            model.selectFullscreenTab(tab: tab)
        }
    }

    var body: some View {
        VStack(spacing: 8) {
            infoRow()
            VirlTalkBarView(model: model, voice: model.voice)
            VirlDiscordBarView(model: model, virl: model.database.virl, discord: model.discord)
            if isPortrait {
                VirlSourceBarView(model: model)
                StreamButton(show: model.show)
                tabBar()
            } else {
                HStack(spacing: 8) {
                    VirlSourceBarView(model: model)
                    StreamButton(show: model.show)
                        .frame(width: 170)
                    tabBar()
                        .frame(width: 240)
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.top, 14)
        .padding(.bottom, isPortrait ? 0 : 8)
        .background {
            LinearGradient(colors: [.clear, .black.opacity(0.55), .black.opacity(0.8)],
                           startPoint: .top,
                           endPoint: .bottom)
                .ignoresSafeArea()
                .allowsHitTesting(false)
        }
    }
}
