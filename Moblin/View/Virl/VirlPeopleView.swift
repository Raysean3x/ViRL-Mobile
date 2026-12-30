import SwiftUI

private struct PersonPictureView: View {
    let model: Model
    let person: ToolkitPerson

    private func path() -> String {
        "/people/thumb?id=\(person.id.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "")"
    }

    var body: some View {
        VirlRemotePictureView(model: model, path: path(), image: "video.slash", active: person.live)
            .frame(width: 88, height: 50)
            .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}

private struct PersonView: View {
    let model: Model
    let person: ToolkitPerson
    let onSwitch: (Bool) -> Void

    private func status() -> LocalizedStringKey {
        if person.main {
            "Main picture"
        } else if person.on, person.live {
            "On your stream"
        } else if person.on {
            "Shows as soon as they send"
        } else if person.live {
            "Ready"
        } else {
            "Not sending"
        }
    }

    var body: some View {
        HStack(spacing: 12) {
            PersonPictureView(model: model, person: person)
            VStack(alignment: .leading, spacing: 2) {
                Text(person.name)
                    .lineLimit(1)
                Text(status())
                    .font(.footnote)
                    .foregroundStyle(person.on && person.live ? Color.green : Color.secondary)
            }
            Spacer(minLength: 0)
            Toggle("", isOn: Binding(get: {
                person.on
            }, set: { on in
                onSwitch(on)
            }))
            .labelsHidden()
            .disabled(person.main)
            .accessibilityLabel(person.name)
        }
        if let link = person.link, let url = URL(string: link) {
            ShareLink(item: url) {
                Label("Send the link again", systemImage: "square.and.arrow.up")
            }
        }
    }
}

private struct InviteView: View {
    let model: Model
    @ObservedObject var toolkit: ToolkitProvider
    @State private var name = ""
    @State private var hours = 24

    private func invite() {
        let known = Set(toolkit.people?.people.map(\.id) ?? [])
        Task { @MainActor in
            await model.sendToolkitPeople(ToolkitPeopleRequest(action: "invite",
                                                               name: name.trim(),
                                                               hours: String(hours)))
            if let person = toolkit.people?.people.first(where: { !known.contains($0.id) }) {
                toolkit.newGuest = person
                name = ""
            }
        }
    }

    var body: some View {
        VirlSectionView(title: "Invite someone") {
            VirlCardView {
                VStack(alignment: .leading, spacing: 12) {
                    TextField("Their name", text: $name)
                        .padding(.horizontal, 12)
                        .frame(height: 40)
                        .background(VirlTheme.tile)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    HStack {
                        Text("Link works for")
                        Spacer()
                        Picker("Link works for", selection: $hours) {
                            Text("3 hours").tag(3)
                            Text("1 day").tag(24)
                            Text("1 week").tag(168)
                        }
                        .labelsHidden()
                    }
                    if let guest = toolkit.newGuest, let link = guest.link, let url = URL(string: link) {
                        ShareLink(item: url) {
                            Label("Send the link to \(guest.name)", systemImage: "square.and.arrow.up")
                                .bold()
                        }
                        if !guest.page {
                            Text("""
                            This link needs the Moblin app. For links that open in any browser, turn on Use it \
                            away from home in ViRL Toolkit.
                            """)
                            .font(.system(size: 12))
                            .foregroundStyle(VirlTheme.soft)
                        }
                    }
                }
                .font(.system(size: 14))
                .foregroundStyle(.white)
            }
            VirlTileButton(title: String(localized: "Make an invite link"), image: "link", height: 54) {
                invite()
            }
            .disabled(toolkit.sendingPeople)
            Text("""
            They open the link on their phone and tap Use this phone's camera. No app needed. \
            Nobody is on your stream until you turn them on here.
            """)
            .font(.system(size: 12))
            .foregroundStyle(VirlTheme.soft)
        }
    }
}

private struct SharedScreenView: View {
    @Binding var choice: SharedScreenChoice
    let supported: Bool
    let onChange: () -> Void

    private func layoutTile(title: String, image: String, layout: String) -> some View {
        VirlTileButton(title: title, image: image, isOn: choice.layout == layout, height: 60) {
            choice.layout = layout
            onChange()
        }
    }

    private func soundTile(title: String, image: String, sound: String) -> some View {
        VirlTileButton(title: title, image: image, isOn: choice.sound == sound, height: 60) {
            choice.sound = sound
            onChange()
        }
    }

    private func cornerTile(title: String, image: String, corner: String) -> some View {
        VirlTileButton(title: title, image: image, isOn: choice.corner == corner, height: 54) {
            choice.corner = corner
            onChange()
        }
    }

    private func nudgeText() -> String {
        let seconds = String(format: "%.1f", abs(choice.nudge))
        if choice.nudge > 0.05 {
            return String(localized: "They're held back \(seconds) s")
        } else if choice.nudge < -0.05 {
            return String(localized: "You're held back \(seconds) s")
        } else {
            return String(localized: "Automatic")
        }
    }

    private func slider(title: LocalizedStringKey, value: Binding<Double>, range: ClosedRange<Double>,
                        step: Double, text: String) -> some View
    {
        VirlCardView {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(title)
                    Spacer()
                    Text(text)
                        .foregroundStyle(VirlTheme.soft)
                        .monospacedDigit()
                }
                .font(.system(size: 13))
                .foregroundStyle(.white)
                Slider(value: value, in: range, step: step) { editing in
                    if !editing {
                        onChange()
                    }
                }
            }
        }
    }

    var body: some View {
        if supported {
            VirlSectionView(title: "How it looks") {
                VirlTileGrid(columns: 2) {
                    layoutTile(title: String(localized: "Side by side"),
                               image: "rectangle.split.2x1.fill",
                               layout: "side")
                    layoutTile(title: String(localized: "In a corner"),
                               image: "pip.fill",
                               layout: "corner")
                }
            }
        }
        if choice.layout == "corner" || !supported {
            VirlTileGrid(columns: 4) {
                cornerTile(title: String(localized: "Top left"), image: "arrow.up.left", corner: "tl")
                cornerTile(title: String(localized: "Top right"), image: "arrow.up.right", corner: "tr")
                cornerTile(title: String(localized: "Bottom left"), image: "arrow.down.left", corner: "bl")
                cornerTile(title: String(localized: "Bottom right"), image: "arrow.down.right", corner: "br")
            }
            slider(
                title: "Size",
                value: $choice.size,
                range: 15 ... 50,
                step: 1,
                text: "\(Int(choice.size))%"
            )
        } else {
            VirlCardView {
                Toggle("Show the whole picture", isOn: Binding(get: {
                    choice.whole
                }, set: { on in
                    choice.whole = on
                    onChange()
                }))
                .font(.system(size: 13))
                .foregroundStyle(.white)
            }
        }
        if supported {
            VirlSectionView(title: "What viewers hear") {
                VirlTileGrid {
                    soundTile(title: String(localized: "Both"), image: "person.2.wave.2.fill", sound: "both")
                    soundTile(
                        title: String(localized: "Only you"),
                        image: "person.wave.2.fill",
                        sound: "main"
                    )
                    soundTile(title: String(localized: "Only them"), image: "ear.fill", sound: "other")
                }
            }
            VirlSectionView(title: "Line up the two videos") {
                slider(title: "Timing",
                       value: $choice.nudge,
                       range: -3 ... 3,
                       step: 0.1,
                       text: nudgeText())
                Text("""
                It lines itself up. If one still runs ahead, move the slider until a clap or a word matches.
                """)
                .font(.system(size: 12))
                .foregroundStyle(VirlTheme.soft)
            }
        }
    }
}

struct SharedScreenChoice: Equatable {
    var corner = "br"
    var size = 28.0
    var layout = "corner"
    var sound = "both"
    var nudge = 0.0
    var whole = false
}

struct VirlPeopleView: View {
    let model: Model
    @ObservedObject var toolkit: ToolkitProvider
    @State private var choice = SharedScreenChoice()

    private func isSupported() -> Bool {
        toolkit.people?.layout != nil
    }

    private func send(_ request: ToolkitPeopleRequest) {
        Task { @MainActor in
            await model.sendToolkitPeople(request)
        }
    }

    private func show(id: String) {
        send(ToolkitPeopleRequest(action: "show",
                                  id: id,
                                  corner: choice.corner,
                                  size: Int(choice.size),
                                  layout: choice.layout,
                                  sound: choice.sound,
                                  nudge: Int((choice.nudge * 1000).rounded()),
                                  whole: choice.whole))
    }

    private func setPerson(person: ToolkitPerson, on: Bool) {
        if on {
            show(id: person.id)
        } else {
            send(ToolkitPeopleRequest(action: "hide"))
        }
    }

    private func choiceChanged() {
        if let person = toolkit.people?.people.first(where: { $0.on }) {
            show(id: person.id)
        }
    }

    private func load() {
        guard let people = toolkit.people else {
            return
        }
        choice = SharedScreenChoice(corner: people.corner,
                                    size: Double(people.size),
                                    layout: people.layout ?? "corner",
                                    sound: people.sound ?? "both",
                                    nudge: Double(people.nudge ?? 0) / 1000,
                                    whole: people.whole ?? false)
    }

    var body: some View {
        VirlPanelView(title: "Shared screen") {
            if let peopleError = toolkit.peopleError {
                VirlCardView {
                    Text(peopleError)
                        .font(.system(size: 13))
                        .foregroundStyle(VirlTheme.bad)
                }
            }
            if let people = toolkit.people?.people, !people.isEmpty {
                VirlSectionView(title: "Who's on with you") {
                    ForEach(people) { person in
                        VirlCardView {
                            VStack(alignment: .leading, spacing: 10) {
                                PersonView(model: model, person: person) { on in
                                    setPerson(person: person, on: on)
                                }
                                if person.guest {
                                    Button(role: .destructive) {
                                        send(ToolkitPeopleRequest(action: "remove", id: person.id))
                                    } label: {
                                        Label("Remove guest", systemImage: "trash")
                                            .font(.system(size: 13))
                                    }
                                }
                            }
                            .foregroundStyle(.white)
                        }
                    }
                }
                VirlTalkCardView(model: model, voice: model.voice)
                SharedScreenView(choice: $choice, supported: isSupported(), onChange: choiceChanged)
            }
            InviteView(model: model, toolkit: toolkit)
        }
        .task {
            await model.updateToolkitPeople()
            load()
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 2_000_000_000)
                await model.updateToolkitPeople()
            }
        }
        .onDisappear {
            toolkit.newGuest = nil
        }
    }
}
