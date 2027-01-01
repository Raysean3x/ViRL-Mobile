import SwiftUI

private let orbRed = Color(red: 1, green: 0.231, blue: 0.231)
private let orbColors = [
    Color(red: 0.53, green: 0.28, blue: 1),
    Color(red: 0.95, green: 0.24, blue: 0.63),
    Color(red: 1, green: 0.54, blue: 0.24),
]

struct WelcomeCardView: View {
    let image: String
    let title: LocalizedStringKey
    let text: LocalizedStringKey
    var isOn = false
    var mark: Bool?

    private func markView(isGood: Bool) -> some View {
        Image(systemName: isGood ? "checkmark" : "xmark")
            .font(.system(size: 15, weight: .bold))
            .foregroundStyle(isGood ? VirlTheme.good : VirlTheme.bad)
            .frame(width: 34, height: 34)
            .background(Circle().fill(VirlTheme.tile))
            .padding(14)
            .transition(.scale.combined(with: .opacity))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Image(systemName: image)
                .font(.system(size: 25, weight: .medium))
                .frame(height: 36)
            Text(title)
                .font(.system(size: 19, weight: .bold))
            Text(text)
                .font(.system(size: 15))
                .foregroundStyle(VirlTheme.soft)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .foregroundStyle(.white)
        .multilineTextAlignment(.leading)
        .padding(16)
        .frame(width: 290, height: 146, alignment: .topLeading)
        .background(isOn ? VirlTheme.accentStrong : VirlTheme.card)
        .overlay(alignment: .topTrailing) {
            if let mark {
                markView(isGood: mark)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 22))
        .overlay {
            RoundedRectangle(cornerRadius: 22)
                .strokeBorder(isOn ? VirlTheme.accent : .white.opacity(0.1), lineWidth: 2)
        }
    }
}

struct WelcomeButtonView: View {
    let title: LocalizedStringKey
    var width: CGFloat = 250
    var isLight = false

    var body: some View {
        Text(title)
            .font(.system(size: 17, weight: .bold))
            .foregroundStyle(isLight ? .black : .white)
            .frame(width: width, height: 52)
            .background(Capsule().fill(isLight ? .white : VirlTheme.accentStrong))
            .overlay {
                Capsule()
                    .strokeBorder(.white.opacity(0.2), lineWidth: 1.5)
            }
            .contentShape(Capsule())
    }
}

struct WelcomePressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

struct WelcomeAccountRowView: View {
    let platform: Platform
    let account: String?

    var body: some View {
        HStack(spacing: 14) {
            Image(platform.imageName())
                .resizable()
                .scaledToFit()
                .frame(width: 24, height: 24)
            VStack(alignment: .leading, spacing: 1) {
                Text(platform.name())
                    .font(.system(size: 17, weight: .bold))
                Text(account ?? String(localized: "Sign in"))
                    .font(.system(size: 14))
                    .foregroundStyle(VirlTheme.soft)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            Image(systemName: account == nil ? "chevron.right" : "checkmark")
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(account == nil ? VirlTheme.soft : VirlTheme.good)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 18)
        .frame(width: 450, height: 60)
        .background(VirlTheme.card)
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .contentShape(Rectangle())
    }
}

struct WelcomeOrbView: View {
    let start: Date
    let from: CGRect
    let to: CGPoint
    let size: CGFloat

    private func color(pose: OrbPose) -> Color {
        Color(red: 1, green: 1 - 0.769 * pose.redness, blue: 1 - 0.769 * pose.redness)
    }

    private func glow(pose: OrbPose, age: Double) -> some View {
        ZStack {
            ForEach(orbColors.indices, id: \.self) { index in
                let angle = 9 * age + 2.1 * Double(index)
                Circle()
                    .fill(orbColors[index].opacity(0.75 * min(pose.glow, 1)))
                    .frame(width: 1.9 * size * (0.7 + pose.glow), height: 1.9 * size * (0.7 + pose.glow))
                    .blur(radius: 14)
                    .offset(x: 10 * cos(angle), y: 10 * sin(angle))
            }
        }
    }

    private func orb(pose: OrbPose) -> some View {
        Capsule()
            .fill(color(pose: pose))
            .overlay {
                Capsule()
                    .fill(RadialGradient(colors: [.white.opacity(0.5 * pose.redness), .clear],
                                         center: UnitPoint(x: 0.34, y: 0.3),
                                         startRadius: 0,
                                         endRadius: 0.6 * pose.height))
            }
            .overlay {
                Text("Take me in")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(.black)
                    .fixedSize()
                    .opacity(pose.labelOpacity)
            }
            .clipShape(Capsule())
            .frame(width: pose.width, height: pose.height)
            .scaleEffect(x: pose.stretch, y: pose.squeeze)
            .rotationEffect(.radians(pose.angle))
    }

    private func ring(age: Double, center: CGPoint, reach: Double) -> some View {
        let part = min(max(age / 0.5, 0), 1)
        let grown = 1 - pow(1 - part, 3)
        return Circle()
            .stroke(orbRed, lineWidth: 2.5)
            .frame(width: size * (0.9 + reach * grown), height: size * (0.9 + reach * grown))
            .opacity(part > 0 && part < 1 ? 0.9 * (1 - part) : 0)
            .position(center)
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 60)) { timeline in
            let age = max(timeline.date.timeIntervalSince(start), 0)
            let pose = OrbPose(age: age, from: from, to: to, size: size)
            ZStack {
                ring(age: age - 0.54, center: CGPoint(x: from.midX, y: from.midY), reach: 5.6)
                ring(age: age - LiquidStage.hitSeconds, center: to, reach: 6)
                ring(age: age - LiquidStage.hitSeconds - 0.12, center: to, reach: 4.2)
                if pose.isVisible {
                    ZStack {
                        glow(pose: pose, age: age)
                        orb(pose: pose)
                    }
                    .position(x: pose.x, y: pose.y)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct WelcomeKickKeyView: View {
    let model: Model
    @Binding var presenting: Bool
    let onDone: () -> Void
    @State private var server = ""
    @State private var key = ""

    private func isReady() -> Bool {
        let url = cleanUrl(url: server)
        return !key.trim().isEmpty && !url
            .isEmpty && isValidUrl(url: url, rtmpStreamKeyRequired: false) == nil
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Stream URL", text: $server)
                        .textInputAutocapitalization(.never)
                        .disableAutocorrection(true)
                    SecureField("Stream key", text: $key)
                        .textInputAutocapitalization(.never)
                        .disableAutocorrection(true)
                } footer: {
                    Text("""
                    Kick doesn't share these with apps. Copy both from kick.com, under Creator Dashboard, \
                    Settings, Stream URL and Key. Never show your key to anyone.
                    """)
                }
                Section {
                    TextButtonView("Save") {
                        model.setPhoneStreamUrl(server: cleanUrl(url: server), key: key)
                        presenting = false
                        onDone()
                    }
                    .disabled(!isReady())
                }
            }
            .navigationTitle("Stream to Kick")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Later") {
                        presenting = false
                        onDone()
                    }
                }
            }
        }
    }
}
