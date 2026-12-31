import SwiftUI

private extension GameMapColor {
    func color() -> Color {
        Color(red: red / 255, green: green / 255, blue: blue / 255)
    }
}

private extension GameMapLook {
    func title() -> LocalizedStringKey {
        switch self {
        case .neon:
            "Neon city"
        case .street:
            "Street"
        case .quest:
            "Fantasy"
        case .battle:
            "Battle"
        case .visor:
            "Sci-fi"
        case .retro:
            "Retro"
        }
    }
}

private struct LookPictureView: View {
    let palette: GameMapPalette

    private func road(width: CGFloat, height: CGFloat, x: CGFloat, y: CGFloat) -> some View {
        Rectangle()
            .fill(palette.road.color())
            .frame(width: width, height: height)
            .offset(x: x, y: y)
    }

    private func picture() -> some View {
        ZStack {
            palette.land.color()
            Rectangle()
                .fill(palette.water.color())
                .frame(width: 60, height: 60)
                .offset(x: 48, y: 36)
            ZStack {
                road(width: 140, height: 6, x: 0, y: -14)
                road(width: 140, height: 4, x: 0, y: 14)
                road(width: 5, height: 120, x: -26, y: 0)
                road(width: 7, height: 120, x: 6, y: 0)
                Rectangle()
                    .fill(palette.route.color())
                    .frame(width: 5, height: 28)
                    .offset(x: 6, y: 1)
                Rectangle()
                    .fill(palette.route.color())
                    .frame(width: 50, height: 5)
                    .offset(x: 28, y: -14)
            }
            .rotationEffect(.degrees(-10))
            Image(systemName: "location.north.fill")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(palette.arrow.color())
                .shadow(color: .black.opacity(0.6), radius: 1)
                .offset(x: 9, y: 16)
        }
    }

    var body: some View {
        switch palette.shape {
        case .wide:
            picture()
                .frame(width: 84, height: 58)
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(palette.frame.color(), lineWidth: 2))
        case .round:
            picture()
                .frame(width: 58, height: 58)
                .clipShape(Circle())
                .overlay(Circle().stroke(palette.frame.color(), lineWidth: 2))
        case .square:
            picture()
                .frame(width: 58, height: 58)
                .clipShape(Rectangle())
                .overlay(Rectangle().stroke(palette.frame.color(), lineWidth: 2))
        }
    }
}

private struct LookButtonView: View {
    let look: GameMapLook
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button {
            action()
        } label: {
            VStack(spacing: 6) {
                LookPictureView(palette: look.palette())
                    .frame(height: 60)
                Text(look.title())
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(isSelected ? VirlTheme.accent : .white)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background(isSelected ? VirlTheme.accent.opacity(0.16) : .clear)
            .clipShape(RoundedRectangle(cornerRadius: VirlTheme.corner))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}

private struct DestinationView: View {
    let model: Model
    @ObservedObject var virl: SettingsVirl
    @ObservedObject var gameMap: GameMapState
    @State private var text = ""

    private func messageText(message: GameMapMessage) -> LocalizedStringKey {
        switch message {
        case .notFound:
            "Nothing found. Try the name with the city."
        case .noRoute:
            "No route found. Try another way to travel."
        case .badLink:
            "Couldn't read that link. Type the name of the place instead."
        }
    }

    var body: some View {
        Section {
            if let destination = virl.gameMap.destination {
                VStack(alignment: .leading, spacing: 2) {
                    Text(destination.name)
                    if let left = gameMap.left {
                        Text(left)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    } else if !virl.gameMap.isOn {
                        Text("Shows when the map is on.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                Button(role: .destructive) {
                    model.clearGameMapDestination()
                } label: {
                    Text("Stop the route")
                }
            } else {
                HStack {
                    TextField("A place, or a Google Maps link", text: $text)
                        .autocorrectionDisabled()
                        .submitLabel(.search)
                        .onSubmit {
                            model.findGameMapDestination(text: text)
                        }
                    if gameMap.isSearching {
                        ProgressView()
                    }
                }
                ForEach(gameMap.found) { found in
                    Button {
                        text = ""
                        model.setGameMapDestination(name: found.name, point: found.point)
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(found.name)
                                .foregroundStyle(.white)
                            Text(found.address)
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            if let message = gameMap.message {
                Text(messageText(message: message))
                    .font(.footnote)
                    .foregroundStyle(VirlTheme.bad)
            }
            Picker("Travel", selection: $virl.gameMap.travel) {
                ForEach(SettingsVirlGameMapTravel.allCases, id: \.self) {
                    Text($0.toString())
                }
            }
            .onChange(of: virl.gameMap.travel) { _ in
                model.restartGameMapRoute()
            }
        } header: {
            Text("Where to")
        } footer: {
            Text("""
            In Google Maps, tap Share on a place, copy the link and paste it here. ViRL works out its own \
            route, so it can differ a little from the one in Google Maps.
            """)
        }
        .onChange(of: virl.gameMap.destination) { _ in
            text = ""
        }
    }
}

struct VirlGameMapView: View {
    let model: Model
    @ObservedObject var virl: SettingsVirl
    @ObservedObject var gameMap: GameMapState
    @ObservedObject var database: SettingsLocation
    @ObservedObject var location: Location
    @State private var presentingHome = false

    init(model: Model, virl: SettingsVirl, gameMap: GameMapState) {
        self.model = model
        self.virl = virl
        self.gameMap = gameMap
        database = model.database.location
        location = gameMap.location
    }

    private func turnOn(on: Bool) {
        if on, !virl.gameMap.askedHome, database.privacyRegions.isEmpty {
            presentingHome = true
        } else {
            virl.gameMap.askedHome = true
            model.setGameMap(on: on)
        }
    }

    private func looks() -> some View {
        Section {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                ForEach(GameMapLook.allCases, id: \.self) { look in
                    LookButtonView(look: look, isSelected: look == virl.gameMap.look) {
                        virl.gameMap.look = look
                    }
                }
            }
            .padding(.vertical, 4)
        } header: {
            Text("Look")
        }
    }

    private func place() -> some View {
        Section {
            Picker("Corner", selection: $virl.gameMap.corner) {
                Text("Top left").tag(SettingsAlignment.topLeft)
                Text("Top right").tag(SettingsAlignment.topRight)
                Text("Bottom left").tag(SettingsAlignment.bottomLeft)
                Text("Bottom right").tag(SettingsAlignment.bottomRight)
            }
            HStack {
                Text("Size")
                Slider(value: $virl.gameMap.size, in: 18 ... 50, step: 1)
            }
            Picker("Zoom", selection: $virl.gameMap.zoom) {
                ForEach(SettingsVirlGameMapZoom.allCases, id: \.self) {
                    Text($0.toString())
                }
            }
            Toggle("Turn with me", isOn: $virl.gameMap.turns)
            Toggle("Show distance and time left", isOn: $virl.gameMap.showLeft)
        } header: {
            Text("On the video")
        }
    }

    private func privacy() -> some View {
        Section {
            Button {
                virl.gameMap.askedHome = true
                model.hideGameMapAroundHere()
            } label: {
                Text(gameMap.waitingForHome ? "Finding where you are…" : "Hide the map around here")
            }
            .disabled(!virl.gameMap.isOn || gameMap.waitingForHome)
            if !database.privacyRegions.isEmpty {
                NavigationLink {
                    LocationSettingsView(location: database,
                                         locationManager: model.locationManager,
                                         stream: Binding(get: { model.stream }, set: { model.stream = $0 }))
                } label: {
                    Text("Hidden places: \(database.privacyRegions.count)")
                }
            }
            Picker("Show me", selection: $virl.gameMap.delayMinutes) {
                Text("Live").tag(0)
                Text("1 minute late").tag(1)
                Text("3 minutes late").tag(3)
                Text("5 minutes late").tag(5)
            }
        } header: {
            Text("Stay safe")
        } footer: {
            Text("""
            Viewers can see where you are. Hide the map around home, and show it late if you don't want \
            people to find you. The route and the place you're going to also stay hidden there.
            """)
        }
    }

    var body: some View {
        Form {
            Section {
                Toggle("Game map", isOn: Binding(get: {
                    virl.gameMap.isOn
                }, set: { on in
                    turnOn(on: on)
                }))
                if location.isDenied {
                    Text("Allow location for ViRL Mobile in the iPhone's settings.")
                        .font(.footnote)
                        .foregroundStyle(VirlTheme.bad)
                }
            } footer: {
                Text("""
                A small map on your stream, like in a game. You can also add a Game map button to your main \
                screen.
                """)
            }
            looks()
            DestinationView(model: model, virl: virl, gameMap: gameMap)
            place()
            privacy()
        }
        .navigationTitle("Game map")
        .virlWidePage(model: model)
        .onChange(of: virl.gameMap) { _ in
            model.gameMapChanged()
        }
        .confirmationDialog("Viewers will see where you are",
                            isPresented: $presentingHome,
                            titleVisibility: .visible)
        {
            Button("I'm home now. Hide it around here") {
                virl.gameMap.askedHome = true
                model.setGameMap(on: true)
                model.hideGameMapAroundHere()
            }
            Button("I'm not home. Show it") {
                virl.gameMap.askedHome = true
                model.setGameMap(on: true)
            }
        }
    }
}
