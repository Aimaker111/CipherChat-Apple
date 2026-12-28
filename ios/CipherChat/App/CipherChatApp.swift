import SwiftUI
import FirebaseCore
import GoogleSignIn

@main
struct CipherChatApp: App {
    @StateObject private var appState: AppState
    @Environment(\.scenePhase) private var scenePhase

    init() {
        if FirebaseApp.app() == nil, Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist") != nil {
            FirebaseApp.configure()
        }
        _appState = StateObject(wrappedValue: AppState())
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(appState)
                .preferredColorScheme(appState.theme.colorScheme)
                .onOpenURL { url in
                    GIDSignIn.sharedInstance.handle(url)
                }
                .task {
                    if FirebaseApp.app() != nil {
                        await appState.bootstrap()
                    }
                }
                .onChange(of: scenePhase) { newPhase in
                    appState.handleScenePhase(newPhase)
                }
                .alert(
                    "Account Suspended",
                    isPresented: Binding(
                        get: { appState.suspendedReason != nil },
                        set: { if !$0 { appState.suspendedReason = nil } }
                    )
                ) {
                    Button("OK", role: .cancel) {
                        appState.suspendedReason = nil
                    }
                } message: {
                    Text(appState.suspendedReason ?? "")
                }
        }
    }
}

private struct RootView: View {
    @EnvironmentObject private var appState: AppState

    var body: some View {
        ZStack {
            appState.theme.backgroundGradient.ignoresSafeArea()

            if Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist") == nil {
                VStack(spacing: 14) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.largeTitle)
                        .foregroundColor(.orange)
                    Text("Firebase Not Configured")
                        .font(.title3.weight(.bold))
                        .foregroundColor(appState.theme.onSurface)
                    Text("Add your real GoogleService-Info.plist to CipherChat/Config/ in Xcode (bundle ID: com.aistudio.cipherchat.mvqxtp) and update the URL scheme in Info.plist.")
                        .font(.subheadline)
                        .multilineTextAlignment(.center)
                        .foregroundColor(appState.theme.onSurfaceVariant)
                        .padding(.horizontal, 28)
                }
            } else {
                switch appState.sessionState {
                case .loading:
                    VStack(spacing: 16) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 24, style: .continuous)
                                .fill(appState.theme.accentGradient)
                                .frame(width: 84, height: 84)
                            Image(systemName: "lock.shield.fill")
                                .font(.system(size: 38, weight: .semibold))
                                .foregroundColor(appState.theme.onPrimary)
                        }
                        Text("CipherChat")
                            .font(.system(size: 26, weight: .bold))
                            .foregroundColor(appState.theme.onSurface)
                        ProgressView()
                            .tint(appState.theme.primary)
                    }
                case .signedIn:
                    MainTabView()
                case .signedOut, .signingIn, .suspended, .failed:
                    LoginView()
                }
            }
        }
    }
}
