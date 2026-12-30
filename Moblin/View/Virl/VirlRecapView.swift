import SwiftUI

private struct RecapTileView: View {
    let title: LocalizedStringKey
    let value: String
    let image: String

    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: image)
                .font(.system(size: 14))
                .foregroundStyle(VirlTheme.accent)
                .frame(height: 18)
            Text(value)
                .font(.system(size: 17, weight: .bold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(title)
                .font(.system(size: 11))
                .foregroundStyle(VirlTheme.soft)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 6)
        .frame(maxWidth: .infinity, minHeight: 76)
        .background(VirlTheme.tile)
        .clipShape(RoundedRectangle(cornerRadius: VirlTheme.corner))
        .accessibilityElement(children: .combine)
    }
}

struct VirlRecapView: View {
    let recap: LiveRecap

    private func activities() -> [SettingsVirlActivity] {
        SettingsVirlActivity.allCases.filter { recap.activities[$0.rawValue] != nil }
    }

    var body: some View {
        VirlPanelView(title: "Stream recap") {
            VirlCardView {
                VStack(alignment: .leading, spacing: 4) {
                    Text(formatRecapTime(seconds: recap.seconds()))
                        .font(.system(size: 34, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                    Text("Time live")
                        .font(.system(size: 13))
                        .foregroundStyle(VirlTheme.soft)
                    Text(verbatim: """
                    \(recap.start.formatted(date: .abbreviated, time: .shortened)) – \
                    \(recap.end.formatted(date: .omitted, time: .shortened))
                    """)
                    .font(.system(size: 13))
                    .foregroundStyle(VirlTheme.soft)
                }
            }
            VirlSectionView(title: "Viewers and chat") {
                VirlTileGrid {
                    RecapTileView(title: "Most viewers",
                                  value: countFormatter.format(recap.peakViewers),
                                  image: "eye")
                    RecapTileView(title: "Average",
                                  value: countFormatter.format(recap.averageViewers()),
                                  image: "chart.bar")
                    RecapTileView(title: "Messages",
                                  value: countFormatter.format(recap.messages),
                                  image: "message")
                    RecapTileView(title: "Chatters",
                                  value: countFormatter.format(recap.chatters),
                                  image: "person.2")
                    if let drops = recap.drops {
                        RecapTileView(
                            title: "Signal drops",
                            value: String(drops),
                            image: "wifi.exclamationmark"
                        )
                    }
                    if let voiceSeconds = recap.voiceSeconds, voiceSeconds > 0 {
                        RecapTileView(title: "Voice only",
                                      value: formatRecapTime(seconds: voiceSeconds),
                                      image: "waveform")
                    }
                    if let breakSeconds = recap.breakSeconds, breakSeconds > 0 {
                        RecapTileView(title: "On break",
                                      value: formatRecapTime(seconds: breakSeconds),
                                      image: "cup.and.saucer")
                    }
                }
            }
            if !activities().isEmpty {
                VirlSectionView(title: "Activity") {
                    VirlTileGrid {
                        ForEach(activities(), id: \.self) { activity in
                            RecapTileView(title: LocalizedStringKey(activity.toString()),
                                          value: countFormatter
                                              .format(recap.activities[activity.rawValue] ?? 0),
                                          image: activity.image())
                        }
                    }
                }
            }
            if !recap.moments.isEmpty {
                VirlSectionView(title: "Moments you marked") {
                    VirlTileGrid {
                        ForEach(Array(recap.moments.enumerated()), id: \.offset) { _, seconds in
                            Text(formatRecapTime(seconds: seconds))
                                .font(.system(size: 14, weight: .semibold))
                                .monospacedDigit()
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity, minHeight: 40)
                                .background(VirlTheme.tile)
                                .clipShape(RoundedRectangle(cornerRadius: VirlTheme.corner))
                        }
                    }
                }
            }
        }
    }
}

struct VirlRecapsView: View {
    let model: Model
    @ObservedObject var state: VirlRecapState

    var body: some View {
        Form {
            if state.recaps.isEmpty {
                Text("A recap shows up here after each stream.")
                    .foregroundStyle(.secondary)
            } else {
                Section {
                    ForEach(state.recaps) { recap in
                        NavigationLink {
                            VirlRecapView(recap: recap)
                                .virlPanel()
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(recap.start.formatted(date: .abbreviated, time: .shortened))
                                Text("""
                                \(formatRecapTime(seconds: recap.seconds())) live, \
                                \(recap.peakViewers) most viewers
                                """)
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .onDelete { offsets in
                        model.deleteRecaps(offsets: offsets)
                    }
                } footer: {
                    Text("""
                    Time live counts from when you go live to viewers until you end the stream, not from \
                    when you start your camera.
                    """)
                }
            }
        }
        .navigationTitle("Stream recaps")
    }
}

struct VirlRecapSheetModifier: ViewModifier {
    @ObservedObject var state: VirlRecapState

    func body(content: Content) -> some View {
        content
            .sheet(item: $state.presented) { recap in
                NavigationStack {
                    VirlRecapView(recap: recap)
                        .virlPanel()
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button("Close") {
                                    state.presented = nil
                                }
                            }
                        }
                }
            }
    }
}
