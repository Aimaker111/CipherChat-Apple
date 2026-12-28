import SwiftUI

enum AppPlatformInfo {
    #if os(macOS)
    static let platformName = "macOS"
    static let keychainName = "macOS Keychain"
    #else
    static let platformName = "iOS"
    static let keychainName = "iOS Keychain"
    #endif
}

extension View {
    /// Applies `.navigationBarTitleDisplayMode(.inline)` on iOS while remaining a no-op on macOS.
    @ViewBuilder
    func inlineNavTitle() -> some View {
        #if os(iOS)
        self.navigationBarTitleDisplayMode(.inline)
        #else
        self
        #endif
    }

    /// Gives sheets a comfortable desktop minimum size on macOS without constraining iOS sheets.
    @ViewBuilder
    func desktopSheetFrame(minWidth: CGFloat = 460, minHeight: CGFloat = 420) -> some View {
        #if os(macOS)
        self.frame(minWidth: minWidth, minHeight: minHeight)
        #else
        self
        #endif
    }

    /// Uses native grouped form appearance on macOS while keeping default iOS form styling.
    @ViewBuilder
    func platformGroupedForm() -> some View {
        #if os(macOS)
        self.formStyle(.grouped)
        #else
        self
        #endif
    }

    /// Adds Command+Return keyboard shortcut on macOS for multi-line message composers.
    @ViewBuilder
    func macCommandReturnShortcut() -> some View {
        #if os(macOS)
        self.keyboardShortcut(.return, modifiers: .command)
        #else
        self
        #endif
    }
}


// Native components shared by the iOS and macOS targets.
struct CipherIcon: View {
    let name: String
    var size: CGFloat = 20

    var body: some View {
        Image("lucide-" + name)
            .renderingMode(.template)
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

struct CipherPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.78 : 1)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: configuration.isPressed)
    }
}

struct CipherCard: ViewModifier {
    let theme: CipherThemeSpec
    var radius: CGFloat = 20

    func body(content: Content) -> some View {
        content
            .background(RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(theme.cardSurface)
                .shadow(color: .black.opacity(theme.isDark ? 0.18 : 0.06), radius: 12, x: 0, y: 4))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous)
                .strokeBorder(theme.divider.opacity(0.85), lineWidth: 1)
                .allowsHitTesting(false))
    }
}

extension View {
    func cipherCard(_ theme: CipherThemeSpec, radius: CGFloat = 20) -> some View {
        modifier(CipherCard(theme: theme, radius: radius))
    }
}

struct CipherHeading: View {
    let eyebrow: String
    let title: String
    var subtitle: String? = nil
    let theme: CipherThemeSpec

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(eyebrow.uppercased())
                .font(.caption.weight(.bold))
                .tracking(2)
                .foregroundColor(theme.primary)
            Text(title)
                .font(.largeTitle.weight(.bold))
                .tracking(-0.8)
                .foregroundColor(theme.onSurface)
                .accessibilityAddTraits(.isHeader)
            if let subtitle {
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundColor(theme.onSurfaceVariant)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct CipherLoadingView: View {
    let title: String
    let theme: CipherThemeSpec

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(0..<4) { _ in
                HStack(spacing: 12) {
                    Circle().fill(theme.surface2).frame(width: 42, height: 42)
                    VStack(alignment: .leading, spacing: 8) {
                        Capsule().fill(theme.surface2).frame(width: 110, height: 10)
                        Capsule().fill(theme.surface2).frame(width: 165, height: 8)
                    }
                    Spacer(minLength: 0)
                }
            }
            Text(title).font(.caption).foregroundColor(theme.onSurfaceVariant)
        }
        .padding(20)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
    }
}

struct CipherSignInCard: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false

    private var signingIn: Bool {
        if case .signingIn = appState.sessionState { return true }
        return false
    }

    var body: some View {
        let theme = appState.theme
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 24) {
                    VStack(spacing: 14) {
                        CipherIcon(name: "lock-keyhole", size: 38)
                            .foregroundColor(theme.onPrimary)
                            .frame(width: 80, height: 80)
                            .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(theme.accentGradient))
                            .shadow(color: theme.primary.opacity(0.25), radius: 18, y: 8)
                        Text("CipherChat")
                            .font(.system(.largeTitle, design: .rounded).weight(.bold))
                            .tracking(-1)
                            .foregroundColor(theme.onSurface)
                        Text("Private conversations, beautifully simple.")
                            .font(.subheadline)
                            .foregroundColor(theme.onSurfaceVariant)
                            .multilineTextAlignment(.center)
                    }
                    VStack(alignment: .leading, spacing: 16) {
                        Text("Welcome back")
                            .font(.title2.weight(.bold))
                            .foregroundColor(theme.onSurface)
                            .accessibilityAddTraits(.isHeader)
                        Text("Sign in to access your encrypted conversations.")
                            .font(.subheadline)
                            .foregroundColor(theme.onSurfaceVariant)
                        if let error = appState.activeBannerError {
                            Text(error)
                                .font(.footnote)
                                .foregroundColor(.red)
                                .accessibilityLabel("Sign in error: \(error)")
                        }
                        Button {
                            Task { await appState.signInWithGoogle(openAdminIfEligible: appState.openAdminAfterSignIn) }
                        } label: {
                            HStack(spacing: 10) {
                                if signingIn { ProgressView().tint(theme.onPrimary) }
                                else { CipherIcon(name: "user-round", size: 19) }
                                Text(signingIn ? "Signing in…" : "Continue with Google")
                                    .font(.headline)
                            }
                            .foregroundColor(theme.onPrimary)
                            .frame(maxWidth: .infinity, minHeight: 54)
                            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(theme.accentGradient))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(CipherPressStyle())
                        .disabled(signingIn)
                        .accessibilityIdentifier("google_sign_in_button")
                        HStack(alignment: .top, spacing: 8) {
                            CipherIcon(name: "shield-check", size: 16)
                            Text("Your private keys stay in this device’s keychain.")
                                .font(.caption)
                        }
                        .foregroundColor(theme.onSurfaceVariant)
                    }
                    .padding(24)
                    .cipherCard(theme)
                }
                .frame(maxWidth: 420)
                .padding(24)
                .frame(maxWidth: .infinity, minHeight: geometry.size.height)
                .opacity(appeared ? 1 : 0)
            }
        }
        .background(theme.backgroundGradient.ignoresSafeArea())
        .onAppear {
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.25)) { appeared = true }
        }
    }
}

extension View {
    @ViewBuilder
    func cipherHideTabBarInDetail() -> some View {
        #if os(iOS)
        self.toolbar(.hidden, for: .tabBar)
        #else
        self
        #endif
    }
}
