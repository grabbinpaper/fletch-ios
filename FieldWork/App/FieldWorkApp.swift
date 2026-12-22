import SwiftUI
import SwiftData

@main
struct FieldWorkApp: App {
    @State private var appState: AppState

    init() {
        // Clerk has to be running before AppState's Supabase client asks it for a token.
        AuthManager.configure()
        SFBrandFont.applyToNavigationBars()
        SFBrandFont.applyToTabBadges()
        _appState = State(initialValue: AppState())
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .tint(.sfAccentStrong)
                .environment(appState)
                .modelContainer(appState.modelContainer)
        }
    }
}

struct RootView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var brandNamespace
    @State private var sessionChecked = false
    @State private var launchPlayed = false
    /// The full launch animation plays once, the first time the app is opened; later opens get the quick one.
    @AppStorage("hasPlayedFullLaunch") private var hasPlayedFullLaunch = false
    @State private var launchStyle: SFLaunchView.Style =
        UserDefaults.standard.bool(forKey: "hasPlayedFullLaunch") ? .quick : .full

    private var isLaunching: Bool { appState.isCheckingAuth || !sessionChecked || !launchPlayed }

    var body: some View {
        ZStack {
            if isLaunching {
                SFLaunchView(style: launchStyle)
                    .transition(.opacity)
                    // Tap to skip; it still waits for the session check, so login never flashes past.
                    .onTapGesture { finishLaunchAnimation() }
            } else if appState.isAuthenticated {
                MainTabView()
                    .transition(.opacity)
            } else {
                LoginView()
                    .transition(.opacity)
            }
        }
        .environment(\.sfBrandNamespace, brandNamespace)
        // Launch and sign-in sit on the black brand ground, so the status bar has to be light there.
        .preferredColorScheme(isLaunching || !appState.isAuthenticated ? .dark : nil)
        .locationOffAlert()
        .task {
            await appState.checkExistingSession()
            withAnimation(.smooth(duration: 0.45)) { sessionChecked = true }
        }
        .task {
            // Let the animation play out even when the session comes back instantly.
            if !reduceMotion { try? await Task.sleep(for: launchStyle.duration) }
            finishLaunchAnimation()
        }
    }

    private func finishLaunchAnimation() {
        guard !launchPlayed else { return }
        hasPlayedFullLaunch = true
        withAnimation(.smooth(duration: 0.45)) { launchPlayed = true }
    }
}
