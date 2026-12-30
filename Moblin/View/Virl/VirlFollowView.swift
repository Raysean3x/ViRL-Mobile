import SwiftUI

private struct SubjectCornersShape: Shape {
    func path(in rect: CGRect) -> Path {
        let length = min(rect.width, rect.height, 72) * 0.28
        var path = Path()
        for (corner, x, y) in [
            (CGPoint(x: rect.minX, y: rect.minY), length, length),
            (CGPoint(x: rect.maxX, y: rect.minY), -length, length),
            (CGPoint(x: rect.minX, y: rect.maxY), length, -length),
            (CGPoint(x: rect.maxX, y: rect.maxY), -length, -length),
        ] {
            path.move(to: CGPoint(x: corner.x + x, y: corner.y))
            path.addLine(to: corner)
            path.addLine(to: CGPoint(x: corner.x, y: corner.y + y))
        }
        return path
    }
}

struct VirlFollowOverlayView: View {
    let model: Model
    @ObservedObject var state: VirlState
    @ObservedObject var follow: VirlFollowState
    let size: CGSize

    private func text() -> LocalizedStringKey? {
        guard follow.cameraSupported else {
            return "Follow Me needs one of the iPhone's own cameras"
        }
        return switch follow.gimbal {
        case .off, .searching, .connecting:
            "Connecting to your gimbal"
        case .bluetoothOff:
            "Turn on Bluetooth to use your gimbal"
        case .notFound:
            "Can't find your gimbal. Turn it on and close DJI Mimo."
        case .connected:
            follow.subject == nil ? "Tap a person or thing to follow" : nil
        }
    }

    private func box(subject: CGRect) -> CGRect {
        let x = model.isFrontCameraMirroredOnScreenOnly() ? 1 - subject.maxX : subject.minX
        return CGRect(x: x * size.width,
                      y: subject.minY * size.height,
                      width: subject.width * size.width,
                      height: subject.height * size.height)
    }

    var body: some View {
        if follow.on, !state.previewPaused, !state.hidden {
            ZStack {
                if let subject = follow.subject {
                    let box = box(subject: subject)
                    SubjectCornersShape()
                        .stroke(VirlTheme.accent,
                                style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                        .shadow(color: .black.opacity(0.4), radius: 2)
                        .frame(width: box.width, height: box.height)
                        .position(x: box.midX, y: box.midY)
                        .animation(.linear(duration: 0.08), value: box)
                }
                if let text = text() {
                    VStack {
                        Text(text)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.white)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(Capsule().fill(.black.opacity(0.55)))
                            .padding(10)
                        Spacer()
                    }
                }
            }
            .frame(width: size.width, height: size.height)
            .clipped()
            .allowsHitTesting(false)
        }
    }
}

struct VirlFollowSettingsView: View {
    let model: Model
    @ObservedObject var virl: SettingsVirl
    @ObservedObject var follow: VirlFollowState

    private func gimbalText() -> String {
        switch follow.gimbal {
        case .off:
            String(localized: "Not connected")
        case .bluetoothOff:
            String(localized: "Bluetooth is off")
        case .searching:
            String(localized: "Looking for it")
        case .notFound:
            String(localized: "Not found")
        case .connecting:
            String(localized: "Connecting")
        case .connected:
            if let batteryPercent = follow.batteryPercent {
                String(localized: "Connected, \(batteryPercent)% battery")
            } else {
                String(localized: "Connected")
            }
        }
    }

    private func tiltReversed() -> Binding<Bool> {
        Binding(get: {
            virl.followTiltReversed ?? false
        }, set: { on in
            virl.followTiltReversed = on
            model.updateFollowSettings()
        })
    }

    var body: some View {
        Section {
            Toggle("Follow Me", isOn: Binding(get: {
                follow.on
            }, set: { on in
                model.setFollowMe(on: on)
            }))
            TextItemLocalizedView(name: "Gimbal", value: gimbalText())
            Picker("Turning speed", selection: $virl.followSpeed) {
                Text("Slow")
                    .tag(FollowSpeed.slow)
                Text("Medium")
                    .tag(FollowSpeed.medium)
                Text("Fast")
                    .tag(FollowSpeed.fast)
            }
            .onChange(of: virl.followSpeed) { _ in
                model.updateFollowSettings()
            }
            Toggle("Trigger starts and stops it", isOn: $virl.followTrigger)
                .onChange(of: virl.followTrigger) { _ in
                    model.updateFollowSettings()
                }
            Picker("M button", selection: $virl.gimbalAction) {
                ForEach(SettingsVirlGimbalAction.allCases, id: \.self) {
                    Text($0.toString())
                }
            }
            .onChange(of: virl.gimbalAction) { _ in
                model.updateFollowSettings()
            }
        } header: {
            Text("DJI Osmo Mobile 6")
        } footer: {
            Text("""
            Close DJI Mimo first. Only one app can use the gimbal at a time. Tap a person or thing in the \
            video to follow it. Moving the joystick changes where they sit in the picture. The trigger and M \
            button work with one short press, after the gimbal has connected.
            """)
        }
        Section {
            Toggle("Reverse left and right", isOn: $virl.followPanReversed)
                .onChange(of: virl.followPanReversed) { _ in
                    model.updateFollowSettings()
                }
            Toggle("Reverse up and down", isOn: tiltReversed())
            TextButtonView("Forget this gimbal") {
                model.forgetGimbal()
            }
        } footer: {
            Text("""
            Only if it turns away from you. The first time, the gimbal nods once to learn up and down. \
            Forget it to do that again.
            """)
        }
    }
}
