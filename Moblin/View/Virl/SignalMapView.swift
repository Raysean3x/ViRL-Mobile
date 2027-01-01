import MapKit
import SwiftUI

private func signalMapColor(level: SignalMapLevel) -> Color {
    switch level {
    case .good:
        .green
    case .weak:
        .yellow
    case .poor:
        .red
    }
}

@available(iOS 17.0, *)
private struct SignalMapMapView: View {
    let spots: [SignalMapSpot]

    var body: some View {
        Map {
            UserAnnotation()
            ForEach(spots) { spot in
                MapCircle(center: CLLocationCoordinate2D(latitude: spot.latitude, longitude: spot.longitude),
                          radius: 30)
                    .foregroundStyle(signalMapColor(level: spot.level).opacity(0.55))
            }
        }
        .mapControls {
            MapUserLocationButton()
            MapCompass()
        }
    }
}

private struct LegendView: View {
    let level: SignalMapLevel
    let text: LocalizedStringKey

    var body: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(signalMapColor(level: level))
                .frame(width: 10, height: 10)
            Text(text)
                .font(.footnote)
        }
    }
}

struct SignalMapView: View {
    let model: Model
    @ObservedObject var virl: SettingsVirl
    @ObservedObject var signalMap: SignalMapProvider
    @ObservedObject var location: Location
    @State private var presentingClear = false

    var body: some View {
        Form {
            Section {
                Toggle("Remember my signal", isOn: $virl.signalMap.animation(.virlOpen))
                    .onChange(of: virl.signalMap) { _ in
                        model.signalMapChanged()
                    }
                if virl.signalMap {
                    Toggle("Warn me before weak spots", isOn: $virl.signalMapWarnings)
                }
            } footer: {
                VirlHelpView {
                    Text("""
                    While you're live away from home, the app notes how good your signal is where you are. \
                    The map stays on this phone.
                    """)
                }
            }
            if virl.signalMap, location.isDenied {
                Section {
                    Text("Allow ViRL Mobile to use your location in iOS Settings.")
                        .foregroundStyle(.red)
                }
            }
            Section {
                if signalMap.spots.isEmpty {
                    Text("Nothing here yet. Start your camera while you're out and the map fills in.")
                        .foregroundStyle(.secondary)
                } else if #available(iOS 17.0, *) {
                    SignalMapMapView(spots: signalMap.spots)
                        .frame(height: 340)
                        .listRowInsets(EdgeInsets())
                    HStack(spacing: 16) {
                        LegendView(level: .good, text: "Good")
                        LegendView(level: .weak, text: "Weak")
                        LegendView(level: .poor, text: "Bad")
                    }
                } else {
                    Text("The map needs iOS 17 or later.")
                }
            }
            if !signalMap.spots.isEmpty {
                Section {
                    TextButtonView("Erase the map") {
                        presentingClear = true
                    }
                    .tint(.red)
                    .confirmationDialog("", isPresented: $presentingClear) {
                        Button("Erase the map", role: .destructive) {
                            model.clearSignalMap()
                        }
                    }
                }
            }
        }
        .navigationTitle("Signal map")
        .virlWidePage(model: model)
        .onAppear {
            model.updateSignalMapSpots()
        }
    }
}
