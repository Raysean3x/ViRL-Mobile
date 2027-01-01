import SwiftUI

private let stageWidth: CGFloat = 900
private let stageHeight: CGFloat = 420
private let platforms: [Platform] = [.twitch, .youTube, .kick]

private enum Item: Hashable {
    case logo
    case title
    case text
    case first
    case second
    case row(Int)
    case button
}

private struct Motion {
    var x: CGFloat = 0
    var y: CGFloat = 0
    var scale: CGFloat = 1
    var angle: Double = 0
    var opacity: Double = 1
}

private extension Platform {
    func dropColor() -> SlideColor {
        switch self {
        case .twitch:
            SlideColor(red: 0.57, green: 0.27, blue: 1)
        case .youTube:
            SlideColor(red: 1, green: 0.05, blue: 0.2)
        default:
            SlideColor(red: 0.3, green: 0.95, blue: 0.15)
        }
    }
}

@MainActor
private func haptic(_ style: UIImpactFeedbackGenerator.FeedbackStyle) {
    UIImpactFeedbackGenerator(style: style).impactOccurred()
}

private func rest(_ seconds: Double) async {
    try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
}

struct VirlWelcomeView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let model: Model
    @ObservedObject var welcome: VirlWelcome
    @ObservedObject var state: VirlState
    @ObservedObject var virl: SettingsVirl
    let isIntroDone: Bool
    @State private var shown: Set<Item> = []
    @State private var gone: Set<Item> = []
    @State private var waterLevel = 0.0
    @State private var isBusy = false
    @State private var isPhone = true
    @State private var hasPicked = false
    @State private var name = ""
    @State private var skipsRest = false
    @FocusState private var isNaming: Bool
    @State private var camera: Bool?
    @State private var mic: Bool?
    @State private var demoAccounts: Set<Platform> = []
    @State private var dropped: Set<Platform> = []
    @State private var note: LocalizedStringKey?
    @State private var canSkipKey = false
    @State private var leaveStart: Date?
    @State private var isCovered = true
    @State private var presentingKickLogin = false
    @State private var presentingKickKey = false
    @State private var presentingScanner = false

    private func scale(size: CGSize) -> CGFloat {
        min(size.width / stageWidth, size.height / stageHeight, 1.5)
    }

    private func toLiquid(x: CGFloat, size: CGSize) -> Double {
        Double((x - stageWidth / 2) * scale(size: size) * 2 / max(min(size.width, size.height), 1))
    }

    private func waterline(size: CGSize) -> CGFloat {
        let scale = max(scale(size: size), 0.01)
        let top = (size.height - stageHeight * scale) / 2
        return (size.height * (1 - waterLevel) - top) / scale
    }

    private func rise(to level: Double, seconds: Double = 0.9) {
        welcome.liquid.stage.rise(to: level, seconds: seconds, time: welcome.liquid.now())
        withAnimation(.easeInOut(duration: seconds)) {
            waterLevel = level
        }
    }

    private func splash(x: CGFloat, height: Double, size: CGSize) {
        welcome.liquid.stage.splash(x: toLiquid(x: x, size: size), height: height, time: welcome.liquid.now())
        haptic(.light)
    }

    private func enter(step: VirlWelcomeStep, items: [Item]) {
        gone = []
        shown = []
        note = nil
        welcome.step = step
        Task { @MainActor in
            await rest(0.03)
            for (index, item) in items.enumerated() {
                withAnimation(.spring(response: 0.5, dampingFraction: 0.64).delay(0.09 * Double(index))) {
                    _ = shown.insert(item)
                }
            }
        }
    }

    private func leave(items: [Item], animation: Animation) {
        withAnimation(animation) {
            gone.formUnion(items)
        }
    }

    private func run(_ steps: @escaping @MainActor () async -> Void) {
        guard !isBusy else {
            return
        }
        isBusy = true
        Task { @MainActor in
            await steps()
            isBusy = false
        }
    }

    private func begin() {
        name = virl.phoneName
        guard welcome.mode == .whole else {
            rise(to: 0.16)
            askName()
            return
        }
        rise(to: 0.13)
        enter(step: .hello, items: [.logo, .title, .text, .button])
    }

    private func getStarted(size: CGSize) async {
        haptic(.light)
        leave(items: [.logo, .title, .text], animation: .easeOut(duration: 0.28))
        leave(items: [.button], animation: .easeIn(duration: 0.32))
        await rest(0.3)
        splash(x: 450, height: 0.42, size: size)
        rise(to: 0.24)
        await rest(0.28)
        askName()
    }

    private func askName() {
        enter(step: .name, items: [.title, .text, .first, .button])
        Task { @MainActor in
            await rest(0.6)
            isNaming = true
        }
    }

    private func nameDone(size: CGSize) async {
        isNaming = false
        haptic(.light)
        model.savePhoneName(name: name)
        leave(items: [.title, .text, .first, .button], animation: .easeOut(duration: 0.28))
        await rest(0.25)
        splash(x: 450, height: 0.4, size: size)
        guard welcome.mode == .whole else {
            rise(to: -0.1, seconds: 0.9)
            await rest(0.55)
            withAnimation(.easeOut(duration: 0.4)) {
                isCovered = false
            }
            await rest(0.45)
            welcome.end()
            return
        }
        guard !skipsRest else {
            await flood()
            return
        }
        rise(to: 0.28)
        await rest(0.28)
        enter(step: .choose, items: [.first, .second, .title, .text])
    }

    private func skip() {
        if welcome.step == .hello {
            skipsRest = true
            run {
                leave(items: [.logo, .title, .text, .button], animation: .easeOut(duration: 0.28))
                await rest(0.3)
                askName()
            }
        } else {
            run(flood)
        }
    }

    private func choose(isPhone: Bool, size: CGSize) async {
        self.isPhone = isPhone
        hasPicked = true
        haptic(.light)
        let (picked, other): (Item, Item) = isPhone ? (.first, .second) : (.second, .first)
        leave(items: [.title, .text], animation: .easeOut(duration: 0.25))
        await rest(0.14)
        leave(items: [other], animation: .easeIn(duration: 0.46))
        await rest(0.38)
        splash(x: isPhone ? 601 : 299, height: 0.36, size: size)
        leave(items: [picked], animation: .easeIn(duration: 0.44))
        await rest(0.36)
        splash(x: isPhone ? 299 : 601, height: 0.4, size: size)
        rise(to: 0.35)
        await rest(0.3)
        enter(step: .permissions, items: [.title, .first, .second, .button])
    }

    private func allow(size _: CGSize) async {
        haptic(.light)
        var (canSee, canHear) = (true, true)
        if !welcome.isDemo {
            (canSee, canHear) = await model.requestCameraAndMic()
        }
        withAnimation(.virlPop) {
            camera = canSee
        }
        await rest(0.16)
        withAnimation(.virlPop) {
            mic = canHear
        }
        if !canSee || !canHear {
            note = "You can turn this on later in iPhone Settings, under ViRL Mobile."
            await rest(2.2)
        }
        await rest(0.6)
        welcome.liquid.stage.wave(time: welcome.liquid.now())
        haptic(.medium)
        await rest(0.1)
        leave(items: [.first, .title], animation: .easeIn(duration: 0.5))
        await rest(0.14)
        leave(items: [.second, .button], animation: .easeIn(duration: 0.5))
        rise(to: 0.41)
        await rest(0.42)
        if isPhone {
            enter(step: .signIn, items: [.title, .row(0), .row(1), .row(2), .button])
        } else {
            enter(step: .scan, items: [.title, .first, .text, .button])
        }
        await rest(0.9)
        welcome.isAppReady = true
    }

    private func flood() async {
        haptic(.medium)
        rise(to: 1.3, seconds: 1.2)
        await rest(0.25)
        leave(items: [.button, .row(2), .text], animation: .easeOut(duration: 0.18))
        await rest(0.14)
        leave(items: [.row(1), .first, .second], animation: .easeOut(duration: 0.18))
        await rest(0.1)
        leave(items: [.row(0), .title], animation: .easeOut(duration: 0.2))
        welcome.isAppReady = true
        await rest(0.7)
        enter(step: .ready, items: [.logo, .title, .text, .button])
    }

    private func next() {
        guard !welcome.isDemo, !state.accounts.isEmpty, !canSkipKey else {
            run(flood)
            return
        }
        guard !isBusy else {
            return
        }
        isBusy = true
        model.findPhoneStreamUrl { isFound in
            isBusy = false
            if isFound {
                run(flood)
            } else if state.accounts.map(\.platform) == [.kick] {
                presentingKickKey = true
            } else {
                canSkipKey = true
                note = """
                Couldn't get your stream key. On YouTube, turn on live streaming first. Tap Next to go on.
                """
            }
        }
    }

    private func takeMeIn(size: CGSize) async {
        let button = enterFrame(size: size)
        let target = target(size: size)
        let half = max(min(size.width, size.height), 1) / 2
        func place(x: CGFloat, y: CGFloat) -> SIMD2<Double> {
            SIMD2(Double((x - size.width / 2) / half), Double((y - size.height / 2) / half))
        }
        haptic(.medium)
        welcome.step = .leaving
        leaveStart = Date()
        welcome.liquid.stage.leave(orb: place(x: button.midX, y: button.midY),
                                   button: place(x: target.x, y: target.y),
                                   time: welcome.liquid.now())
        leave(items: [.logo, .title, .text], animation: .easeOut(duration: 0.25))
        await rest(0.5)
        isCovered = false
        haptic(.soft)
        await rest(LiquidStage.hitSeconds - 0.5)
        haptic(.heavy)
        model.lightUpWelcomeButton()
        await rest(1.5)
        welcome.end()
    }

    private func enterFrame(size: CGSize) -> CGRect {
        let scale = scale(size: size)
        return CGRect(x: size.width / 2 - 125 * scale,
                      y: size.height / 2 + (300 - 26 - stageHeight / 2) * scale,
                      width: 250 * scale,
                      height: 52 * scale)
    }

    private func target(size: CGSize) -> CGPoint {
        guard let frame = welcome.buttonFrame, frame.width > 0,
              frame.midX > 0, frame.midX < size.width, frame.midY > 0, frame.midY < size.height
        else {
            return CGPoint(x: size.width / 2, y: size.height * 0.9)
        }
        return CGPoint(x: frame.midX, y: frame.midY)
    }

    private func account(platform: Platform) -> String? {
        if welcome.isDemo {
            demoAccounts.contains(platform) ? String(localized: "Signed in") : nil
        } else {
            state.account(platform: platform)?.name
        }
    }

    private func signIn(platform: Platform) {
        guard account(platform: platform) == nil, welcome.isAppReady else {
            return
        }
        haptic(.light)
        if welcome.isDemo {
            demoAccounts.insert(platform)
            return
        }
        model.usePhoneStream()
        switch platform {
        case .twitch:
            model.logInToTwitch()
        case .youTube:
            model.logInToYouTube()
        default:
            presentingKickLogin = model.prepareKickLogin()
        }
    }

    private func signedIn(platforms: Set<Platform>, size: CGSize) {
        guard welcome.step == .signIn else {
            return
        }
        for platform in platforms.subtracting(dropped) {
            dropped.insert(platform)
            canSkipKey = false
            welcome.liquid.stage.drop(x: toLiquid(x: 240, size: size),
                                      color: platform.dropColor(),
                                      time: welcome.liquid.now())
            haptic(.medium)
        }
    }

    private func motion(item: Item) -> Motion {
        guard !reduceMotion else {
            return Motion(opacity: shown.contains(item) && !gone.contains(item) ? 1 : 0)
        }
        if gone.contains(item) {
            return goneMotion(item: item)
        }
        if shown.contains(item) {
            return Motion()
        }
        return hiddenMotion(item: item)
    }

    private func hiddenMotion(item: Item) -> Motion {
        switch (welcome.step, item) {
        case (.choose, .first), (.choose, .second):
            Motion(y: 330)
        case (.permissions, .first), (.permissions, .second):
            Motion(scale: 0.2, opacity: 0)
        case (.signIn, .row), (.scan, .first):
            Motion(x: -130, opacity: 0)
        case (.signIn, _), (.scan, _):
            Motion(x: -70, opacity: 0)
        default:
            Motion(y: 26, opacity: 0)
        }
    }

    private func goneMotion(item: Item) -> Motion {
        switch (welcome.step, item) {
        case (.hello, .button):
            Motion(y: 130, scale: 0.5)
        case (.choose, .first):
            Motion(y: 330, angle: -6)
        case (.choose, .second):
            Motion(y: 330, angle: 12)
        case (.permissions, .first), (.permissions, .second), (.permissions, .button):
            Motion(x: 680, y: -50, angle: 18, opacity: 0)
        default:
            Motion(y: -28, opacity: 0)
        }
    }

    private func place(_ item: Item,
                       x: CGFloat,
                       y: CGFloat,
                       dipHeight: CGFloat? = nil,
                       water: CGFloat = 0,
                       @ViewBuilder content: () -> some View) -> some View
    {
        let motion = motion(item: item)
        let visible = dipHeight.map { max(water + 8 - (y - $0 / 2) - motion.y, 0) } ?? 2000
        return content()
            .mask(alignment: .top) {
                Rectangle()
                    .frame(height: visible + 40)
                    .padding(.horizontal, -40)
                    .offset(y: -40)
            }
            .rotationEffect(.degrees(motion.angle))
            .scaleEffect(motion.scale)
            .offset(x: motion.x, y: motion.y)
            .opacity(motion.opacity)
            .position(x: x, y: y)
    }

    private func title(_ text: LocalizedStringKey, size: CGFloat = 28) -> some View {
        Text(text)
            .font(.system(size: size, weight: .bold))
            .foregroundStyle(.white)
            .fixedSize()
    }

    private func text(_ text: LocalizedStringKey) -> some View {
        Text(text)
            .font(.system(size: 17))
            .foregroundStyle(.white.opacity(0.88))
            .fixedSize()
    }

    private func button(_ title: LocalizedStringKey,
                        width: CGFloat = 250,
                        isLight: Bool = false,
                        action: @escaping () -> Void) -> some View
    {
        Button(action: action) {
            WelcomeButtonView(title: title, width: width, isLight: isLight)
        }
        .buttonStyle(WelcomePressStyle())
    }

    @ViewBuilder
    private func hello(size: CGSize, water: CGFloat) -> some View {
        place(.logo, x: 450, y: 104) {
            VirlLogoView(height: 76)
        }
        place(.title, x: 450, y: 186) {
            title("Go live from anywhere", size: 40)
        }
        place(.text, x: 450, y: 227) {
            text("Your phone, your chat, your stream. Set up in about a minute.")
        }
        place(.button, x: 450, y: 286, dipHeight: 52, water: water) {
            button("Get started") {
                run {
                    await getStarted(size: size)
                }
            }
        }
    }

    private func nameTitle() -> LocalizedStringKey {
        switch welcome.mode {
        case .whole:
            "Name this phone"
        case .newName:
            "One new thing: name this phone"
        case .changeName:
            "Change this phone's name"
        }
    }

    @ViewBuilder
    private func naming(size: CGSize) -> some View {
        place(.title, x: 450, y: 40) {
            title(nameTitle())
        }
        place(.text, x: 450, y: 76) {
            text("Your PC shows it under this name. Handy when you use more than one.")
        }
        place(.first, x: 370, y: 138) {
            TextField("", text: $name, prompt: Text("Main phone").foregroundColor(.white.opacity(0.4)))
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(.white)
                .focused($isNaming)
                .submitLabel(.done)
                .autocorrectionDisabled()
                .padding(.horizontal, 20)
                .frame(width: 400, height: 58)
                .background(Capsule().fill(VirlTheme.card))
                .overlay {
                    Capsule()
                        .strokeBorder(VirlTheme.accent, lineWidth: 2)
                }
                .onSubmit {
                    confirmName(size: size)
                }
        }
        place(.button, x: 670, y: 138) {
            button(welcome.mode == .changeName ? "Save" : "Next", width: 160) {
                confirmName(size: size)
            }
            .opacity(name.trim().isEmpty ? 0.5 : 1)
            .disabled(name.trim().isEmpty)
        }
    }

    private func confirmName(size: CGSize) {
        guard !name.trim().isEmpty else {
            return
        }
        run {
            await nameDone(size: size)
        }
    }

    @ViewBuilder
    private func chooser(size: CGSize, water: CGFloat) -> some View {
        place(.title, x: 450, y: 44) {
            title("How do you want to stream?")
        }
        place(.first, x: 299, y: 154, dipHeight: 146, water: water) {
            Button {
                run {
                    await choose(isPhone: true, size: size)
                }
            } label: {
                WelcomeCardView(image: "iphone",
                                title: "Just my phone",
                                text: "Straight to Twitch, YouTube or Kick",
                                isOn: hasPicked && isPhone)
            }
            .buttonStyle(WelcomePressStyle())
        }
        place(.second, x: 601, y: 154, dipHeight: 146, water: water) {
            Button {
                run {
                    await choose(isPhone: false, size: size)
                }
            } label: {
                WelcomeCardView(image: "desktopcomputer",
                                title: "With my PC and OBS",
                                text: "Your phone is the camera. Needs ViRL Desktop on your PC",
                                isOn: hasPicked && !isPhone)
            }
            .buttonStyle(WelcomePressStyle())
        }
        place(.text, x: 450, y: 256) {
            text("You can change this any time.")
        }
    }

    @ViewBuilder
    private func permissions(size: CGSize) -> some View {
        place(.title, x: 450, y: 44) {
            title("Let ViRL see and hear")
        }
        place(.first, x: 299, y: 150) {
            WelcomeCardView(
                image: "video",
                title: "Camera",
                text: "So people can see your stream",
                mark: camera
            )
        }
        place(.second, x: 601, y: 150) {
            WelcomeCardView(image: "mic", title: "Microphone", text: "So people can hear you", mark: mic)
        }
        place(.button, x: 450, y: 262) {
            button("Allow both") {
                run {
                    await allow(size: size)
                }
            }
        }
    }

    @ViewBuilder
    private func signIn() -> some View {
        place(.title, x: 450, y: 38) {
            title("Where do you stream?")
        }
        ForEach(platforms.indices, id: \.self) { index in
            place(.row(index), x: 450, y: 102 + 69 * CGFloat(index)) {
                Button {
                    signIn(platform: platforms[index])
                } label: {
                    WelcomeAccountRowView(platform: platforms[index],
                                          account: account(platform: platforms[index]))
                }
                .buttonStyle(WelcomePressStyle())
            }
        }
        place(.button, x: 450, y: 310) {
            button("Next", width: 200) {
                next()
            }
        }
    }

    @ViewBuilder
    private func scan() -> some View {
        place(.title, x: 450, y: 44) {
            title("Connect your PC")
        }
        place(.first, x: 450, y: 150) {
            WelcomeCardView(image: "qrcode.viewfinder",
                            title: "Scan the code",
                            text: "Open ViRL Desktop on your PC and point your phone at its code")
        }
        place(.button, x: 450, y: 262) {
            button("Scan") {
                if welcome.isDemo {
                    run(flood)
                } else if welcome.isAppReady {
                    presentingScanner = true
                }
            }
        }
    }

    @ViewBuilder
    private func ready(size: CGSize) -> some View {
        place(.logo, x: 450, y: 122) {
            VirlLogoView(height: 70)
        }
        place(.title, x: 450, y: 200) {
            title("You're ready", size: 40)
        }
        place(.text, x: 450, y: 242) {
            text("Nothing is live yet. You decide when.")
        }
        if welcome.step == .ready {
            place(.button, x: 450, y: 300) {
                button("Take me in", isLight: true) {
                    run {
                        await takeMeIn(size: size)
                    }
                }
            }
        }
    }

    private func stage(size: CGSize) -> some View {
        let water = waterline(size: size)
        return ZStack {
            switch welcome.step {
            case .hello:
                hello(size: size, water: water)
            case .name:
                naming(size: size)
            case .choose:
                chooser(size: size, water: water)
            case .permissions:
                permissions(size: size)
            case .signIn:
                signIn()
            case .scan:
                scan()
            case .ready, .leaving:
                ready(size: size)
            }
            if let note {
                Text(note)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Capsule().fill(.black.opacity(0.7)))
                    .frame(width: 700)
                    .position(x: 450, y: 366)
            }
        }
        .frame(width: stageWidth, height: stageHeight)
        .scaleEffect(scale(size: size))
        .frame(width: size.width, height: size.height)
    }

    @ViewBuilder
    private func skipButton() -> some View {
        if welcome.step == .name, welcome.mode == .changeName {
            closeButton(title: "Cancel") {
                isNaming = false
                welcome.end()
            }
        } else if ![.name, .ready, .leaving].contains(welcome.step) {
            closeButton(title: "Skip") {
                skip()
            }
        }
    }

    private func closeButton(title: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(.white.opacity(0.75))
            .frame(width: 70, height: 44)
            .padding(.trailing, 24)
            .padding(.top, 14)
    }

    private func readyShade() -> some View {
        RadialGradient(
            colors: [.black.opacity(0.7), .clear],
            center: .center,
            startRadius: 40,
            endRadius: 330
        )
        .opacity(welcome.step == .ready ? 1 : 0)
        .animation(.easeOut(duration: 0.35), value: welcome.step)
        .allowsHitTesting(false)
    }

    private func content(size: CGSize) -> some View {
        ZStack {
            Color.black
                .opacity(isCovered ? 1 : 0)
            LiquidView(player: welcome.liquid)
            readyShade()
            stage(size: size)
            if let leaveStart {
                WelcomeOrbView(start: leaveStart,
                               from: enterFrame(size: size),
                               to: target(size: size),
                               size: 34 * scale(size: size))
            }
        }
        .overlay(alignment: .topTrailing) {
            skipButton()
        }
        .onChange(of: state.accounts) { accounts in
            signedIn(platforms: Set(accounts.map(\.platform)), size: size)
        }
        .onChange(of: demoAccounts) { platforms in
            signedIn(platforms: platforms, size: size)
        }
    }

    var body: some View {
        GeometryReader { metrics in
            content(size: metrics.size)
        }
        .ignoresSafeArea()
        .contentShape(Rectangle())
        .environment(\.colorScheme, .dark)
        .onAppear {
            if isIntroDone {
                begin()
            }
        }
        .onChange(of: isIntroDone) { isIntroDone in
            if isIntroDone {
                begin()
            }
        }
        .onChange(of: virl.pcName) { pcName in
            if welcome.step == .scan, !pcName.isEmpty {
                run(flood)
            }
        }
        .modifier(KickLoginSheetModifier(model: model, presenting: $presentingKickLogin))
        .sheet(isPresented: $presentingKickKey) {
            WelcomeKickKeyView(model: model, presenting: $presentingKickKey) {
                run(flood)
            }
        }
        .fullScreenCover(isPresented: $presentingScanner) {
            ToolkitScannerView(model: model, presenting: $presentingScanner)
        }
    }
}
