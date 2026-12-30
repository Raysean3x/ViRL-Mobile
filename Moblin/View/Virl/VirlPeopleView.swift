import SwiftUI

private struct PersonPictureView: View {
    let model: Model
    let person: ToolkitPerson
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            VirlTheme.tile
            if person.live, let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
            } else {
                Image(systemName: "video.slash")
                    .foregroundStyle(VirlTheme.soft)
            }
        }
        .frame(width: 88, height: 50)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .task(id: person.live) {
            while person.live, !Task.isCancelled {
                if let image = await model.toolkitPersonPicture(id: person.id) {
                    self.image = image
                }
                try? await Task.sleep(nanoseconds: 3_000_000_000)
            }
        }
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
        Section {
            TextField("Their name", text: $name)
            Picker("Link works for", selection: $hours) {
                Text("3 hours").tag(3)
                Text("1 day").tag(24)
                Text("1 week").tag(168)
            }
            TextButtonView("Make an invite link") {
                invite()
            }
            .disabled(toolkit.sendingPeople)
            if let guest = toolkit.newGuest, let link = guest.link, let url = URL(string: link) {
                ShareLink(item: url) {
                    Label("Send the link to \(guest.name)", systemImage: "square.and.arrow.up")
                        .bold()
                }
                if !guest.page {
                    Text("""
                    This link needs the Moblin app. For links that open in any browser, turn on Use it away \
                    from home in ViRL Toolkit.
                    """)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                }
            }
        } header: {
            Text("Invite someone")
        } footer: {
            Text("""
            They open the link on their phone and tap Use this phone's camera. No app needed. Nobody is on \
            your stream until you turn them on here.
            """)
        }
    }
}

struct VirlPeopleView: View {
    let model: Model
    @ObservedObject var toolkit: ToolkitProvider
    @State private var corner = "br"
    @State private var size = 28.0

    private func show(id: String) {
        Task { @MainActor in
            await model.sendToolkitPeople(ToolkitPeopleRequest(action: "show",
                                                               id: id,
                                                               corner: corner,
                                                               size: Int(size)))
        }
    }

    private func setPerson(person: ToolkitPerson, on: Bool) {
        if on {
            show(id: person.id)
        } else {
            Task { @MainActor in
                await model.sendToolkitPeople(ToolkitPeopleRequest(action: "hide"))
            }
        }
    }

    private func placeChanged() {
        guard let person = toolkit.people?.people.first(where: { $0.on }) else {
            return
        }
        show(id: person.id)
    }

    private func remove(people: [ToolkitPerson], offsets: IndexSet) {
        for offset in offsets {
            let id = people[offset].id
            Task { @MainActor in
                await model.sendToolkitPeople(ToolkitPeopleRequest(action: "remove", id: id))
            }
        }
    }

    var body: some View {
        Form {
            if let peopleError = toolkit.peopleError {
                Section {
                    Text(peopleError)
                        .foregroundStyle(.red)
                }
            }
            if let people = toolkit.people?.people, !people.isEmpty {
                Section {
                    ForEach(people) { person in
                        VStack(alignment: .leading, spacing: 10) {
                            PersonView(model: model, person: person) { on in
                                setPerson(person: person, on: on)
                            }
                        }
                        .buttonStyle(.borderless)
                        .deleteDisabled(!person.guest)
                    }
                    .onDelete { offsets in
                        remove(people: people, offsets: offsets)
                    }
                } header: {
                    Text("Cameras")
                } footer: {
                    Text("Swipe a guest to remove them.")
                }
                Section {
                    Picker("Corner", selection: $corner) {
                        Text("Top left").tag("tl")
                        Text("Top right").tag("tr")
                        Text("Bottom left").tag("bl")
                        Text("Bottom right").tag("br")
                    }
                    .onChange(of: corner) { corner in
                        if corner != toolkit.people?.corner {
                            placeChanged()
                        }
                    }
                    HStack {
                        Text("Size")
                        Slider(value: $size, in: 15 ... 50, step: 1, onEditingChanged: { editing in
                            if !editing {
                                placeChanged()
                            }
                        })
                    }
                } header: {
                    Text("Where they show")
                }
            }
            InviteView(model: model, toolkit: toolkit)
        }
        .navigationTitle("People")
        .task {
            await model.updateToolkitPeople()
            if let people = toolkit.people {
                corner = people.corner
                size = Double(people.size)
            }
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
