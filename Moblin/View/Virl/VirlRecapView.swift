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
                .font(.system(size: 13))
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

private func reasonText(why: String) -> String {
    switch why {
    case "internet":
        String(localized: "Internet at home")
    case "upload":
        String(localized: "Upload from home")
    case "pc":
        String(localized: "The PC was too busy")
    case "platform":
        String(localized: "Connection to the platform")
    default:
        String(localized: "Phone's signal")
    }
}

private func lineColor(kind: Character) -> Color {
    switch kind {
    case "g":
        VirlTheme.good
    case "w":
        .yellow
    case "v", "x":
        VirlTheme.bad
    case "p":
        VirlTheme.accent
    default:
        VirlTheme.line
    }
}

private struct ReportView: View {
    let report: LiveRecapReport

    private func title() -> String {
        guard let reason = report.mainReason() else {
            return String(localized: "Smooth the whole way")
        }
        let percent = "\(report.smooth)%"
        return String(localized: "\(percent) smooth. Mostly: \(reasonText(why: reason))")
    }

    private func detail(moment: LiveRecapRough) -> String {
        let reason = reasonText(why: moment.why)
        guard moment.why == "signal" else {
            return reason
        }
        return switch moment.worst {
        case "gone":
            String(localized: "\(reason), dropped")
        case "voice":
            String(localized: "\(reason), sound only")
        default:
            String(localized: "\(reason), weak")
        }
    }

    var body: some View {
        VirlSectionView(title: "How the stream held up") {
            VirlCardView {
                VStack(alignment: .leading, spacing: 10) {
                    Text(title())
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white)
                    GeometryReader { geometry in
                        HStack(spacing: 0) {
                            ForEach(Array(report.runs().enumerated()), id: \.offset) { _, run in
                                Rectangle()
                                    .fill(lineColor(kind: run.kind))
                                    .frame(width: geometry.size.width * Double(run.count)
                                        / Double(max(report.line.count, 1)))
                            }
                        }
                    }
                    .frame(height: 12)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                    .accessibilityHidden(true)
                    ForEach(Array(report.rough.enumerated()), id: \.offset) { _, moment in
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Text(formatRecapTime(seconds: moment.at))
                                .monospacedDigit()
                                .foregroundStyle(VirlTheme.soft)
                            Text(detail(moment: moment))
                                .foregroundStyle(.white)
                            Spacer(minLength: 0)
                            Text(Duration.seconds(moment.seconds).formatWithSeconds())
                                .foregroundStyle(VirlTheme.soft)
                        }
                        .font(.system(size: 13))
                    }
                }
            }
        }
    }
}

struct VirlRecapView: View {
    let model: Model
    let recap: LiveRecap
    @ObservedObject var clips: VirlClips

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
            NavigationLink {
                VirlRecapCardView(model: model, recap: recap, virl: model.database.virl)
                    .virlPanel()
            } label: {
                VirlTileLabel(title: String(localized: "Share your stream"),
                              image: "square.and.arrow.up",
                              isOn: true)
            }
            .buttonStyle(.plain)
            if clips.clips.contains(where: { $0.recapId == recap.id }) {
                VirlSectionView(title: "Clips") {
                    VirlClipsGridView(model: model, clips: clips.clips.filter { $0.recapId == recap.id })
                }
            }
            if let report = recap.report {
                ReportView(report: report)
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
                    if let newChatters = recap.newChatters {
                        RecapTileView(title: "New chatters",
                                      value: countFormatter.format(newChatters),
                                      image: "hand.wave")
                    }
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
                            VirlRecapView(model: model, recap: recap, clips: model.virlClips)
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
                    VirlHelpView {
                        Text("""
                        Time live counts from when you go live to viewers until you end the stream, not from \
                        when you start your camera.
                        """)
                    }
                }
            }
        }
        .navigationTitle("Stream recaps")
    }
}

struct VirlRecapSheetModifier: ViewModifier {
    let model: Model
    @ObservedObject var state: VirlRecapState

    func body(content: Content) -> some View {
        content
            .sheet(item: $state.presented) { recap in
                NavigationStack {
                    VirlRecapView(model: model, recap: recap, clips: model.virlClips)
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
