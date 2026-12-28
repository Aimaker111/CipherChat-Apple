import AppKit
import GoogleSignIn

@MainActor
enum PlatformAuthPresenter {
    static func signInWithGoogle(clientID: String, serverClientID: String? = nil) async throws -> GIDSignInResult {
        guard let presentingWindow = NSApplication.shared.keyWindow
                ?? NSApplication.shared.mainWindow
                ?? NSApplication.shared.windows.first else {
            throw NSError(
                domain: "CipherChatAuth",
                code: -2,
                userInfo: [NSLocalizedDescriptionKey: "Unable to find an active macOS window for Google Sign-In."]
            )
        }

        GIDSignIn.sharedInstance.configuration = GIDConfiguration(clientID: clientID, serverClientID: serverClientID)
        return try await GIDSignIn.sharedInstance.signIn(withPresenting: presentingWindow)
    }
}

