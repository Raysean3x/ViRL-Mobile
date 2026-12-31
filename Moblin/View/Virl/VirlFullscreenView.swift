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

    private func info() -> some View {
        VirlInfoRowView(state: model.virlState,
                        night: model.virlNight,
                        status: model.statusTopLeft,
                        uptime: model.streamUptime,
                        recording: model.recording)
        {
            VirlDiscordButtonsView(model: model, discord: model.discord)
        }
    }

    private func infoRow() -> some View {
        HStack(spacing: 8) {
            info()
                .frame(maxWidth: .infinity)
            VirlFullscreenButtonView(model: model, isOn: true)
        }
        .frame(height: 32)
    }

    private func tabBar() -> some View {
        VirlTabBarView(model: model, selected: nil) { tab in
            model.selectFullscreenTab(tab: tab)
        }
    }

    private func sideways() -> some View {
        HStack(spacing: 8) {
            VirlSourceBarView(model: model)
                .frame(minWidth: 200, idealWidth: 200, maxWidth: .infinity)
            StreamButton(show: model.show)
                .frame(width: 130)
            tabBar()
                .frame(width: 216)
        }
    }

    var body: some View {
        VStack(spacing: 8) {
            if isPortrait {
                infoRow()
                VirlTalkBarView(model: model, voice: model.voice)
                VirlSourceBarView(model: model)
                StreamButton(show: model.show)
                tabBar()
            } else {
                VirlTalkBarView(model: model, voice: model.voice)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) {
                        info()
                            .fixedSize(horizontal: true, vertical: false)
                        sideways()
                        VirlFullscreenButtonView(model: model, isOn: true)
                    }
                    VStack(spacing: 4) {
                        infoRow()
                        sideways()
                    }
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.bottom, isPortrait ? 0 : 8)
    }
}
