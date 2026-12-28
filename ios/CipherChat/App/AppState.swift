import Foundation
import SwiftUI
import OSLog
import FirebaseAuth
import FirebaseFirestore

@MainActor
final class AppState: ObservableObject {
    @AppStorage("cipherchat_theme_id") var selectedThemeId: String = "whatsapp_dark" {
        didSet { objectWillChange.send() }
    }

    @Published var sessionState: SessionState = .loading
    @Published var currentUser: User?
    @Published var currentProfile: UserProfile?

    @Published var directoryState: LoadState<[UserProfile]> = .idle
    @Published var chatsState: LoadState<[ChatThread]> = .idle
    @Published var communitiesState: LoadState<[Community]> = .idle
    @Published var groupsState: LoadState<[GroupChat]> = .idle
    @Published var callsState: LoadState<[ActiveCall]> = .idle

    @Published var openAdminAfterSignIn: Bool = false
    @Published var activeBannerError: String?
    @Published var suspendedReason: String?

    let authService = AuthService()
    let chatRepo = ChatRepository()
    let groupRepo = GroupRepository()
    let callRepo = CallRepository()
    let adminRepo = AdminRepository()

    private var listeners: [ListenerRegistration] = []
    private var attachedUid: String?
    private var didBootstrap = false
    private var isSignInInFlight = false
    private var isSigningOut = false
    private var banHandledForUid: String?

    var theme: CipherThemeSpec {
        CipherThemes.theme(forId: selectedThemeId)
    }

    var isAdmin: Bool {
        AppConfig.isAdminUser(currentUser)
    }

    var myUid: String {
        currentUser?.uid ?? ""
    }

    var directory: [UserProfile] {
        directoryState.value ?? []
    }

    var chats: [ChatThread] {
        chatsState.value ?? []
    }

    var communities: [Community] {
        communitiesState.value ?? []
    }

    var groups: [GroupChat] {
        groupsState.value ?? []
    }

    var activeCalls: [ActiveCall] {
        callsState.value ?? []
    }

    var directoryByUid: [String: UserProfile] {
        var map: [String: UserProfile] = [:]
        for user in directory {
            if let uid = user.resolvedId {
                map[uid] = user
            }
        }
        if let profile = currentProfile, let uid = profile.resolvedId {
            map[uid] = profile
        }
        return map
    }

    /// Idempotent session startup: safe if SwiftUI triggers `.task` more than once.
    func bootstrap() async {
        guard !didBootstrap else { return }
        didBootstrap = true
        sessionState = .loading

        guard let user = authService.currentUser else {
            clearSessionState()
            sessionState = .signedOut
            return
        }

        do {
            let profile = try await authService.ensureUserProfileAndKeys(for: user)
            applySignedIn(user: user, profile: profile, openAdminIfEligible: false)
        } catch {
            let ns = error as NSError
            clearSessionState()
            let readable = FirestoreSchema.userReadableError(error)
            if ns.domain == "CipherChatBan" {
                suspendedReason = readable
                sessionState = .suspended(readable)
            } else {
                activeBannerError = readable
                sessionState = .failed(readable)
            }
        }
    }

    func signInWithGoogle(openAdminIfEligible: Bool = false) async {
        guard !isSignInInFlight else { return }
        isSignInInFlight = true
        defer { isSignInInFlight = false }

        activeBannerError = nil
        suspendedReason = nil
        sessionState = .signingIn
        detachListeners()

        do {
            let user = try await authService.signInWithGoogle()
            let profile = try await authService.ensureUserProfileAndKeys(for: user)
            applySignedIn(user: user, profile: profile, openAdminIfEligible: openAdminIfEligible)
        } catch {
            let ns = error as NSError
            Logger(subsystem: "com.aistudio.cipherchat", category: "Auth")
                .error("Google sign-in failed: domain=\(ns.domain, privacy: .public) code=\(ns.code) description=\(ns.localizedDescription, privacy: .public) userInfo=\(String(describing: ns.userInfo), privacy: .public)")

            clearSessionState()
            let readable = FirestoreSchema.userReadableError(error)
            if ns.domain == "CipherChatBan" {
                suspendedReason = readable
                sessionState = .suspended(readable)
            } else {
                activeBannerError = readable
                sessionState = .signedOut
            }
        }
    }

    func switchToAdminAccount() {
        if isAdmin {
            openAdminAfterSignIn = true
        } else {
            Task { await signOut(openAdminNext: true) }
        }
    }

    /// Marks the user offline FIRST while Auth is still valid, then detaches listeners,
    /// signs out, and clears all user-scoped state.
    func signOut(openAdminNext: Bool = false) async {
        guard !isSigningOut else { return }
        isSigningOut = true
        defer { isSigningOut = false }

        let uid = myUid
        detachListeners()
        if !uid.isEmpty {
            await authService.setOnline(false, uid: uid)
        }
        try? authService.signOut()
        clearSessionState()
        openAdminAfterSignIn = openAdminNext
        sessionState = .signedOut
    }

    func handleScenePhase(_ phase: ScenePhase) {
        guard !myUid.isEmpty else { return }
        switch phase {
        case .active:
            Task { await authService.setOnline(true, uid: myUid) }
        case .background:
            Task { await authService.setOnline(false, uid: myUid) }
        default:
            break
        }
    }



    private func applySignedIn(user: User, profile: UserProfile, openAdminIfEligible: Bool) {
        currentUser = user
        currentProfile = profile
        banHandledForUid = nil
        openAdminAfterSignIn = openAdminIfEligible && AppConfig.isAdminUser(user)
        sessionState = .signedIn(profile)
        attachListenersIfNeeded(for: user.uid)
    }

    private func clearSessionState() {
        detachListeners()
        currentUser = nil
        currentProfile = nil
        directoryState = .idle
        chatsState = .idle
        communitiesState = .idle
        groupsState = .idle
        callsState = .idle
        openAdminAfterSignIn = false
        activeBannerError = nil
        attachedUid = nil
    }

    private func attachListenersIfNeeded(for uid: String) {
        guard attachedUid != uid else { return }
        detachListeners()
        attachedUid = uid

        directoryState = .loading
        chatsState = .loading
        communitiesState = .loading
        groupsState = .loading
        callsState = .loading

        listeners.append(chatRepo.listenVerifiedDirectory(excludingUid: uid) { [weak self] state in
            self?.directoryState = state
        })
        listeners.append(chatRepo.listenChats(for: uid) { [weak self] state in
            self?.chatsState = state
        })
        listeners.append(groupRepo.listenCommunities(for: uid) { [weak self] state in
            self?.communitiesState = state
        })
        listeners.append(groupRepo.listenGroups(for: uid) { [weak self] state in
            self?.groupsState = state
        })
        listeners.append(callRepo.listenIncomingCalls(for: uid) { [weak self] state in
            self?.callsState = state
        })
        listeners.append(adminRepo.listenOwnBanStatus(uid: uid) { [weak self] ban in
            guard let self, let ban, self.banHandledForUid != uid else { return }
            self.banHandledForUid = uid
            let reason = ban.reason?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let message = reason.isEmpty
                ? "Your account has been suspended by an administrator."
                : "Your account has been suspended by an administrator.\n\nReason: \(reason)"
            Task { @MainActor in
                self.detachListeners()
                await self.authService.setOnline(false, uid: uid)
                try? self.authService.signOut()
                self.clearSessionState()
                self.suspendedReason = message
                self.sessionState = .suspended(message)
            }
        })
    }

    private func detachListeners() {
        listeners.forEach { $0.remove() }
        listeners.removeAll()
        attachedUid = nil
    }
}
