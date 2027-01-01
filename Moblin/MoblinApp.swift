import SwiftUI

@main
struct MoblinApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject var model: Model
    @State private var showIntro: Bool
    static var globalModel: Model?

    init() {
        let model = Model()
        MoblinApp.globalModel = model
        _model = StateObject(wrappedValue: model)
        _showIntro = State(initialValue: model.database.virl.openingAnimation && !isMac()
            && !UIAccessibility.isReduceMotionEnabled)
    }

    var body: some Scene {
        WindowGroup {
            RootView(model: model, welcome: model.welcome, showIntro: $showIntro)
                .background(VirlTheme.background)
                .scrollIndicators(.never)
                .environmentObject(model)
        }
    }
}

private struct RootView: View {
    let model: Model
    @ObservedObject var welcome: VirlWelcome
    @Binding var showIntro: Bool

    private func mainView() -> some View {
        MainView(
            webBrowserController: model.webBrowserController,
            streamView: StreamView(
                show: model.show,
                cameraPreviewView: CameraPreviewView(model: model),
                streamPreviewView: StreamPreviewView(model: model)
            ),
            createStreamWizard: model.createStreamWizard,
            toast: model.toast,
            orientation: model.orientation,
            quickButtons: model.database.quickButtonsGeneral,
            toolkit: model.toolkit
        )
    }

    var body: some View {
        ZStack {
            if welcome.isAppReady {
                mainView()
            }
            if welcome.isShowing {
                VirlWelcomeView(model: model,
                                welcome: welcome,
                                state: model.virlState,
                                virl: model.database.virl,
                                isIntroDone: !showIntro)
            }
            if showIntro {
                IntroView(presenting: $showIntro)
                    .ignoresSafeArea()
                    .transition(.opacity)
            }
        }
    }
}

struct ExternalScreenContentView: View {
    @StateObject var model: Model

    init() {
        _model = StateObject(wrappedValue: MoblinApp.globalModel!)
    }

    var body: some View {
        ExternalDisplayView(externalDisplay: model.externalDisplay)
            .ignoresSafeArea()
            .scrollIndicators(.never)
            .environmentObject(model)
    }
}

class SceneDelegate: NSObject, UIWindowSceneDelegate {
    func scene(
        _ scene: UIScene,
        willConnectTo session: UISceneSession,
        options connectionOptions: UIScene.ConnectionOptions
    ) {
        guard let model = MoblinApp.globalModel else {
            return
        }
        model.handleSettingsUrls(urls: connectionOptions.urlContexts)
        guard let windowScene = (scene as? UIWindowScene) else {
            return
        }
        if session.role == .windowExternalDisplayNonInteractive {
            model.externalMonitorConnected(windowScene: windowScene)
        }
        #if targetEnvironment(macCatalyst)
        if let titlebar = windowScene.titlebar {
            titlebar.titleVisibility = .hidden
        }
        #endif
    }

    func sceneDidDisconnect(_: UIScene) {
        guard let model = MoblinApp.globalModel else {
            return
        }
        model.externalMonitorDisconnected()
        #if targetEnvironment(macCatalyst)
        model.storeSettings()
        model.replaysStorage.store()
        exit(EXIT_SUCCESS)
        #endif
    }

    func scene(_: UIScene, openURLContexts urlContexts: Set<UIOpenURLContext>) {
        MoblinApp.globalModel?.handleSettingsUrls(urls: urlContexts)
    }
}

class AppDelegate: NSObject, UIApplicationDelegate {
    static var orientationLock: UIInterfaceOrientationMask = .landscape {
        didSet {
            for scene in UIApplication.shared.connectedScenes {
                if let windowScene = scene as? UIWindowScene {
                    windowScene.requestGeometryUpdate(.iOS(interfaceOrientations: orientationLock))
                    windowScene.windows.first?.rootViewController?
                        .setNeedsUpdateOfSupportedInterfaceOrientations()
                }
            }
        }
    }

    func application(
        _: UIApplication,
        configurationForConnecting connectingSceneSession: UISceneSession,
        options _: UIScene.ConnectionOptions
    ) -> UISceneConfiguration {
        let sceneConfig = UISceneConfiguration(
            name: nil,
            sessionRole: connectingSceneSession.role
        )
        sceneConfig.delegateClass = SceneDelegate.self
        return sceneConfig
    }

    func application(
        _: UIApplication,
        willFinishLaunchingWithOptions _: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        true
    }

    func application(
        _: UIApplication,
        didFinishLaunchingWithOptions _: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        true
    }

    func application(_: UIApplication,
                     supportedInterfaceOrientationsFor _: UIWindow?) -> UIInterfaceOrientationMask
    {
        #if targetEnvironment(macCatalyst)
        .all
        #else
        AppDelegate.orientationLock
        #endif
    }
}
