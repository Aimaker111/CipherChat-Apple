import SwiftUI

struct LoginView: View {
    var body: some View {
        CipherSignInCard()
            .background {
                SignInPresentationAnchor()
                    .frame(width: 1, height: 1)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
    }
}
