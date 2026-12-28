import SwiftUI
import UIKit
import GoogleSignIn

/// Keeps a presentation anchor in the SwiftUI window that contains the sign-in button.
struct SignInPresentationAnchor: UIViewControllerRepresentable {
    final class AnchorController: UIViewController {
        override func loadView() {
            let view = UIView(frame: .zero)
            view.isUserInteractionEnabled = false
            view.backgroundColor = .clear
            self.view = view
        }

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            PlatformAuthPresenter.anchor = self
        }
    }

    func makeUIViewController(context: Context) -> AnchorController { AnchorController() }
    func updateUIViewController(_ uiViewController: AnchorController, context: Context) {}
}

@MainActor
enum PlatformAuthPresenter {
    static weak var anchor: UIViewController?

    static func signInWithGoogle(clientID: String) async throws -> GIDSignInResult {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .filter { $0.activationState == .foregroundActive }
        let window = anchor?.viewIfLoaded?.window
            ?? scenes.flatMap(\.windows).first(where: \.isKeyWindow)
            ?? scenes.flatMap(\.windows).first(where: { !$0.isHidden && $0.windowLevel == .normal })
        guard var presenter = window?.rootViewController else {
            throw NSError(domain: "CipherChatAuth", code: -2, userInfo: [
                NSLocalizedDescriptionKey: "The sign-in window is not ready. Please try again."
            ])
        }
        while let presented = presenter.presentedViewController, !presented.isBeingDismissed {
            presenter = presented
        }
        GIDSignIn.sharedInstance.configuration = GIDConfiguration(clientID: clientID)
        return try await GIDSignIn.sharedInstance.signIn(withPresenting: presenter)
    }
}
