import SwiftUI

let settingsHalfWidth = 350.0

private struct AppModeView: View {
    @EnvironmentObject var model: Model
    @ObservedObject var database: Database

    var body: some View {
        Picker("App mode", selection: $database.appMode) {
            ForEach(SettingsAppMode.allCases, id: \.self) {
                Text($0.toString())
            }
        }
        .disabled(model.isLive || model.isRecording)
        .onChange(of: database.appMode) { _ in
            model.appModeChanged()
        }
    }
}

private struct SettingsFormView: View {
    @EnvironmentObject var model: Model
    @Environment(\.isSearching) private var isSearching
    @ObservedObject var database: Database
    let searchText: String
    let searchItems: [SettingsSearchItem]

    var body: some View {
        Group {
            if searchText.isEmpty {
                VirlPanelView(title: "Settings") {
                    if model.isLive {
                        Text("Settings that would stop the stream are disabled when live.")
                            .font(.system(size: 12))
                            .foregroundStyle(VirlTheme.soft)
                    }
                    SettingsContentView(database: database)
                }
            } else {
                Form {
                    SettingsSearchResultsView(items: searchItems, text: searchText)
                }
            }
        }
        .autocorrectionDisabled()
        .textInputAutocapitalization(.never)
        .onChange(of: isSearching) { isSearching in
            model.panelState.searching = isSearching
        }
        .onAppear {
            model.panelState.searching = isSearching
        }
        .onDisappear {
            model.panelState.searching = false
        }
    }
}

struct SettingsView: View {
    @EnvironmentObject var model: Model
    @ObservedObject var database: Database
    @State private var searchText = ""
    @State private var searchItems: [SettingsSearchItem] = []

    private func updateSearchItems() {
        searchItems = searchText.isEmpty ? [] : settingsSearchItems(model: model, database: database)
    }

    var body: some View {
        SettingsFormView(database: database, searchText: searchText, searchItems: searchItems)
            .onChange(of: searchText.isEmpty) { _ in
                updateSearchItems()
            }
            .onAppear {
                updateSearchItems()
            }
            .searchable(text: $searchText, placement: .navigationBarDrawer)
            .navigationTitle("Settings")
    }
}

private struct AccessoriesSettingsView: View {
    @EnvironmentObject var model: Model
    @ObservedObject var database: Database

    var body: some View {
        VirlPanelView(title: "Accessories") {
            VirlTileGrid {
                VirlTileLink(title: String(localized: "DJI devices"), image: "appletvremote.gen1") {
                    DjiDevicesSettingsView(model: model, djiDevices: database.djiDevices)
                }
                VirlTileLink(title: String(localized: "GoPro"), image: "appletvremote.gen1") {
                    GoProSettingsView()
                }
                VirlTileLink(title: String(localized: "Gimbal"), image: "iphone.dock.motorized.viewfinder") {
                    GimbalSettingsView(model: model, gimbal: database.gimbal)
                }
                VirlTileLink(title: String(localized: "Selfie stick"), image: "line.diagonal") {
                    SelfieStickSettingsView(model: model, selfieStick: database.selfieStick)
                }
            }
            VirlTileGrid {
                VirlTileLink(title: String(localized: "Game controllers"), image: "gamecontroller") {
                    GameControllersSettingsView(model: model, database: database)
                }
                if #available(iOS 17.0, *) {
                    VirlTileLink(title: String(localized: "Keyboard"), image: "keyboard") {
                        KeyboardSettingsView(model: model, keyboard: database.keyboard)
                    }
                }
                #if !targetEnvironment(macCatalyst)
                if isPad() {
                    VirlTileLink(title: String(localized: "Stream decks"), image: "square.grid.3x3.square") {
                        StreamDecksSettingsView(model: model,
                                                streamDeck: model.streamDeck,
                                                streamDecks: database.streamDecks)
                    }
                }
                #endif
            }
            VirlTileGrid {
                VirlTileLink(title: String(localized: "Workout devices"), image: "figure.walk.motion") {
                    WorkoutDevicesSettingsView(model: model, workoutDevices: database.workoutDevices)
                }
                VirlTileLink(title: String(localized: "Black Shark coolers"), image: "fan") {
                    BlackSharkCoolerDevicesSettingsView(model: model, blackSharkCoolerDevices: database
                        .blackSharkCoolerDevices)
                }
                VirlTileLink(title: String(localized: "Cat printers"), image: "pawprint") {
                    CatPrintersSettingsView(model: model, catPrinters: database.catPrinters)
                }
                VirlTileLink(title: String(localized: "Tesla"), image: "car.side") {
                    TeslaSettingsView(tesla: model.tesla)
                }
            }
        }
    }
}

private struct InputsSettingsView: View {
    @EnvironmentObject var model: Model
    @ObservedObject var database: Database

    var body: some View {
        VirlPanelView(title: "Extra video and sound") {
            VirlTileGrid {
                VirlTileLink(title: String(localized: "Video inputs"), image: "server.rack") {
                    IngestsSettingsView(model: model, database: database)
                }
                VirlTileLink(title: String(localized: "Media players"),
                             image: "play.rectangle.on.rectangle")
                {
                    MediaPlayersSettingsView(model: model, mediaPlayers: database.mediaPlayers)
                }
                if isMac() {
                    VirlTileLink(
                        title: String(localized: "Screen captures"),
                        image: "rectangle.dashed.badge.record"
                    ) {
                        ScreenCapturesSettingsView(model: model, screenCaptures: database.screenCaptures)
                    }
                }
                VirlTileLink(title: String(localized: "Apple Music"), image: "music.note") {
                    AppleMusicSettingsView(model: model, musicPlaylist: model.musicPlaylist)
                }
            }
            VirlTileGrid {
                VirlTileLink(title: String(localized: "Talkback"), image: "speaker.wave.2.bubble.left") {
                    TalkbackSettingsView(model: model,
                                         mics: database.mics,
                                         talkback: database.talkback)
                }
                VirlTileLink(
                    title: String(localized: "Phone link"),
                    image: "app.connected.to.app.below.fill"
                ) {
                    MoblinkSettingsView(status: model.statusOther, streamer: database.moblink.streamer)
                }
            }
        }
    }
}

private struct AdvancedSettingsView: View {
    @EnvironmentObject var model: Model
    @ObservedObject var database: Database

    var body: some View {
        VirlPanelView(title: "Advanced") {
            VirlTileGrid {
                VirlTileLink(title: String(localized: "Macros"), image: "increase.indent") {
                    MacrosSettingsView(model: model, database: database, macros: database.macros)
                }
                VirlTileLink(title: String(localized: "Location"), image: "location") {
                    LocationSettingsView(
                        location: database.location,
                        locationManager: model.locationManager,
                        stream: $model.stream
                    )
                }
                VirlTileLink(title: String(localized: "Remote control"), image: "appletvremote.gen1") {
                    RemoteControlSettingsView(database: database, stream: $model.stream)
                }
                if isPhone() {
                    VirlTileLink(title: String(localized: "Apple Watch"), image: "applewatch") {
                        WatchSettingsView(model: model, watch: database.watch)
                    }
                }
            }
            if !isMac() {
                VirlCardView {
                    HStack {
                        Text("App mode")
                        Spacer()
                        AppModeView(database: database)
                            .labelsHidden()
                    }
                    .font(.system(size: 14))
                    .foregroundStyle(.white)
                }
            }
            VirlTileGrid {
                VirlTileLink(title: String(localized: "Debug"), image: "ladybug") {
                    DebugSettingsView(model: model, debug: database.debug)
                }
                VirlTileLink(title: String(localized: "Back up and restore"), image: "gearshape") {
                    ImportExportSettingsView(model: model)
                }
                VirlTileLink(title: String(localized: "Setup links"), image: "link.badge.plus") {
                    DeepLinkCreatorSettingsView(deepLinkCreator: database.deepLinkCreator)
                }
            }
            VirlCardView {
                SettingsSaveView(model: model)
            }
            VirlCardView {
                SettingsResetView(model: model)
            }
        }
    }
}

private struct RecordingsMenuSettingsView: View {
    @EnvironmentObject var model: Model
    @ObservedObject var database: Database

    var body: some View {
        VirlPanelView(title: "Recordings") {
            VirlTileGrid {
                VirlTileLink(title: String(localized: "Recordings"), image: "photo.on.rectangle.angled") {
                    RecordingsSettingsView(model: model)
                }
                VirlTileLink(title: String(localized: "Stream recaps"), image: "chart.bar.doc.horizontal") {
                    VirlRecapsView(model: model, state: model.virlRecap)
                }
                VirlTileLink(title: String(localized: "Clips"), image: "scissors") {
                    VirlClipsView(model: model, clips: model.virlClips)
                }
                VirlTileLink(title: String(localized: "Streaming history"), image: "text.book.closed") {
                    StreamingHistorySettingsView(model: model)
                }
            }
        }
    }
}

private struct SettingsContentView: View {
    @EnvironmentObject var model: Model
    @ObservedObject var database: Database

    private func connection() -> some View {
        VirlTileGrid {
            VirlPlusTileView(model: model)
            VirlTileLink(title: String(localized: "ViRL Toolkit"), image: "desktopcomputer") {
                ToolkitView(model: model, virl: database.virl, toolkit: model.toolkit)
            }
            VirlTileLink(title: String(localized: "Stream"), image: "dot.radiowaves.left.and.right") {
                StreamsSettingsView(createStreamWizard: model.createStreamWizard, database: database)
            }
            VirlTileLink(title: String(localized: "Quality and data"), image: "speedometer") {
                VirlDataSettingsView(model: model, stream: model.stream)
            }
            VirlTileLink(title: String(localized: "Weak signal"), image: "wifi.exclamationmark") {
                VirlSignalSettingsView(model: model, virl: database.virl, stream: model.stream)
            }
            VirlTileLink(title: String(localized: "Signal map"), image: "map") {
                SignalMapView(model: model,
                              virl: database.virl,
                              signalMap: model.signalMap,
                              location: model.signalMap.location)
            }
        }
    }

    private func video() -> some View {
        VirlTileGrid {
            VirlTileLink(title: String(localized: "Camera"), image: "camera") {
                CameraSettingsView(database: database, stream: model.stream, color: database.color)
            }
            VirlTileLink(title: String(localized: "Sound"), image: "waveform") {
                AudioSettingsView(database: database,
                                  stream: model.stream,
                                  mic: model.mic,
                                  debug: database.debug,
                                  audio: database.audio)
            }
            VirlTileLink(title: String(localized: "Overlays"), image: "photo.on.rectangle") {
                ScenesSettingsView(model: model, database: database)
            }
            VirlTileLink(title: String(localized: "Game map"), image: "map.fill") {
                VirlGameMapView(model: model, virl: database.virl, gameMap: model.gameMap)
            }
            if isDiscordAvailable {
                VirlTileLink(title: String(localized: "Discord"), image: "headphones") {
                    VirlDiscordView(model: model, virl: database.virl, discord: model.discord)
                }
            }
            VirlTileLink(title: String(localized: "Gimbal"), image: "iphone.dock.motorized.viewfinder") {
                GimbalSettingsView(model: model, gimbal: database.gimbal)
            }
            VirlTileLink(title: String(localized: "Extra inputs"), image: "server.rack") {
                InputsSettingsView(database: database)
            }
            VirlTileLink(title: String(localized: "Recordings"), image: "film.stack") {
                RecordingsMenuSettingsView(database: database)
            }
        }
    }

    private func chat() -> some View {
        VirlTileGrid {
            VirlTileLink(title: String(localized: "Accounts"), image: "person.crop.circle") {
                VirlAccountsView(model: model, state: model.virlState)
            }
            VirlTileLink(title: String(localized: "Chat"), image: "message") {
                ChatSettingsView(model: model,
                                 database: database,
                                 chat: database.chat,
                                 stream: model.stream)
            }
            VirlTileLink(title: String(localized: "Read aloud"), image: "headphones") {
                VirlVoiceView(model: model, virl: database.virl, chat: database.chat)
            }
        }
    }

    private func app() -> some View {
        VirlTileGrid {
            VirlTileLink(title: String(localized: "Main screen"), image: "rectangle.inset.topright.fill") {
                VirlScreenSettingsView(model: model, database: database, virl: database.virl)
            }
            VirlTileLink(title: String(localized: "Look"), image: "paintpalette") {
                VirlLookView()
            }
            VirlTileLink(title: String(localized: "Accessories"), image: "gamecontroller") {
                AccessoriesSettingsView(database: database)
            }
            VirlTileLink(title: String(localized: "Advanced"), image: "slider.horizontal.3") {
                AdvancedSettingsView(database: database)
            }
            VirlTileLink(title: String(localized: "Help"), image: "questionmark.circle") {
                AboutSettingsView(model: model)
            }
        }
    }

    var body: some View {
        VirlSectionView(title: "Connection") {
            connection()
        }
        VirlSectionView(title: "Video and sound") {
            video()
        }
        VirlSectionView(title: "Chat") {
            chat()
        }
        VirlSectionView(title: "App") {
            app()
        }
        VirlLogoView(height: 32)
            .frame(maxWidth: .infinity)
            .padding(.top, 8)
        Text("ViRL Mobile, version \(appVersionAndBuild())")
            .font(.system(size: 13))
            .foregroundStyle(VirlTheme.soft)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .textSelection(.enabled)
    }
}
