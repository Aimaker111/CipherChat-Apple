import SwiftUI
import AppKit
import FirebaseCore
import GoogleSignIn

private enum FirebaseBootstrap {
    static func configureIfNeeded() {
        guard FirebaseApp.app() == nil else { return }
        if Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist") != nil {
            FirebaseApp.configure()
        }
    }
}

@main
struct CipherChatMacApp: App {
    @StateObject private var appState: AppState
    @Environment(\.scenePhase) private var scenePhase
    @State private var selectedSection: MacSection = .chats
    @State private var triggerNewChat = false

    init() {
        FirebaseBootstrap.configureIfNeeded()
        _appState = StateObject(wrappedValue: AppState())
    }

    var body: some Scene {
        WindowGroup("CipherChat") {
            MacRootView(
                selectedSection: $selectedSection,
                triggerNewChat: $triggerNewChat
            )
            .environmentObject(appState)
            .preferredColorScheme(appState.theme.colorScheme)
            .frame(minWidth: 900, minHeight: 620)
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
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
                guard !appState.myUid.isEmpty else { return }
                let uid = appState.myUid
                Task { await appState.authService.setOnline(false, uid: uid) }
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
        .defaultSize(width: 1120, height: 740)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("New Encrypted Chat") {
                    selectedSection = .chats
                    triggerNewChat = true
                }
                .keyboardShortcut("n", modifiers: .command)
                .disabled(!isSignedIn)
            }

            CommandMenu("Navigate") {
                Button("Direct Messages") { selectedSection = .chats }
                    .keyboardShortcut("1", modifiers: .command)
                Button("Communities & Groups") { selectedSection = .communities }
                    .keyboardShortcut("2", modifiers: .command)
                Button("Calls (Signaling Only)") { selectedSection = .calls }
                    .keyboardShortcut("3", modifiers: .command)
                Button("Settings") { selectedSection = .settings }
                    .keyboardShortcut("4", modifiers: .command)
                if appState.isAdmin {
                    Divider()
                    Button("Admin Console") { selectedSection = .admin }
                        .keyboardShortcut("a", modifiers: [.command, .shift])
                }
            }

            CommandGroup(after: .appInfo) {
                if isSignedIn {
                    Divider()
                    Button("Sign Out") {
                        Task { await appState.signOut() }
                    }
                    .keyboardShortcut("q", modifiers: [.command, .option])
                }
            }
        }
    }

    private var isSignedIn: Bool {
        if case .signedIn = appState.sessionState { return true }
        return false
    }
}

private struct MacRootView: View {
    @EnvironmentObject private var appState: AppState
    @Binding var selectedSection: MacSection
    @Binding var triggerNewChat: Bool

    var body: some View {
        ZStack {
            appState.theme.backgroundGradient.ignoresSafeArea()

            if Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist") == nil {
                VStack(spacing: 16) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 40))
                        .foregroundColor(.orange)
                    Text("Firebase Not Configured for macOS")
                        .font(.title2.weight(.bold))
                        .foregroundColor(appState.theme.onSurface)
                    Text("Register a macOS Apple app in Firebase project gen-lang-client-0941288482 with bundle ID com.aistudio.cipherchat.mac, save GoogleService-Info.plist to macos/CipherChatMac/Config/, and update REVERSED_CLIENT_ID in macos/CipherChatMac/App/Info.plist.")
                        .font(.body)
                        .multilineTextAlignment(.center)
                        .foregroundColor(appState.theme.onSurfaceVariant)
                        .frame(maxWidth: 520)
                }
                .padding(32)
            } else {
                switch appState.sessionState {
                case .loading:
                    VStack(spacing: 18) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 24, style: .continuous)
                                .fill(appState.theme.accentGradient)
                                .frame(width: 84, height: 84)
                            Image(systemName: "lock.shield.fill")
                                .font(.system(size: 38, weight: .semibold))
                                .foregroundColor(appState.theme.onPrimary)
                        }
                        Text("CipherChat for Mac")
                            .font(.system(size: 26, weight: .bold))
                            .foregroundColor(appState.theme.onSurface)
                        ProgressView()
                            .tint(appState.theme.primary)
                    }
                case .signedIn:
                    MacMainView(
                        selectedSection: $selectedSection,
                        triggerNewChat: $triggerNewChat
                    )
                case .signedOut, .signingIn, .suspended, .failed:
                    MacLoginView()
                }
            }
        }
    }
}
