import SwiftUI

enum MacSection: String, CaseIterable, Identifiable {
    case chats
    case communities
    case calls
    case settings
    case admin

    var id: String { rawValue }

    var title: String {
        switch self {
        case .chats: return "Direct Messages"
        case .communities: return "Communities"
        case .calls: return "Calls (Signaling)"
        case .settings: return "Settings"
        case .admin: return "Admin Console"
        }
    }

    var cipherIcon: String {
        switch self {
        case .chats: return "messages-square"
        case .communities: return "users-round"
        case .calls: return "phone"
        case .settings: return "settings-2"
        case .admin: return "shield-check"
        }
    }

    var systemImage: String {
        switch self {
        case .chats: return "message.fill"
        case .communities: return "person.3.fill"
        case .calls: return "phone.fill"
        case .settings: return "gearshape.fill"
        case .admin: return "shield.lefthalf.filled"
        }
    }
}

struct MacMainView: View {
    @EnvironmentObject private var appState: AppState
    @Binding var selectedSection: MacSection
    @Binding var triggerNewChat: Bool
    @State private var activeCallToShow: ActiveCall?

    private var visibleSections: [MacSection] {
        appState.isAdmin
            ? MacSection.allCases
            : MacSection.allCases.filter { $0 != .admin }
    }

    var body: some View {
        let theme = appState.theme
        NavigationSplitView {
            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    AvatarView(
                        name: appState.currentProfile?.displayName ?? "You",
                        photoUrl: appState.currentProfile?.photoUrl,
                        size: 38,
                        isOnline: true
                    )
                    VStack(alignment: .leading, spacing: 2) {
                        Text(appState.currentProfile?.displayName ?? "CipherChat")
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(theme.onSurface)
                            .lineLimit(1)
                        Text(appState.isAdmin ? "Verified Admin" : "Encrypted • macOS")
                            .font(.caption2)
                            .foregroundColor(theme.onSurfaceVariant)
                    }
                    Spacer()
                }
                .padding(14)

                Divider()
                Text("WORKSPACE")
                    .font(.caption2.weight(.bold))
                    .tracking(1.8)
                    .foregroundColor(theme.onSurfaceVariant)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 16)
                    .padding(.top, 16)

                List(visibleSections, selection: Binding<MacSection?>(
                    get: { selectedSection },
                    set: { if let next = $0 { selectedSection = next } }
                )) { section in
                    HStack(spacing: 10) {
                        CipherIcon(name: section.cipherIcon, size: 18)
                            .foregroundColor(theme.primary)
                        Text(section.title).font(.subheadline.weight(.medium))
                    }
                    .padding(.vertical, 4)
                    .tag(section)
                }
                .listStyle(.sidebar)
            }
            .navigationSplitViewColumnWidth(min: 200, ideal: 225, max: 270)
        } detail: {
            switch selectedSection {
            case .chats:
                MacChatsSplitView(triggerNewChat: $triggerNewChat)
            case .communities:
                MacCommunitiesSplitView()
            case .calls:
                CallsView { call in
                    activeCallToShow = call
                }
            case .settings:
                SettingsView()
            case .admin:
                if appState.isAdmin {
                    NavigationStack {
                        AdminConsoleView()
                    }
                } else {
                    SettingsView()
                }
            }
        }
        .sheet(item: $activeCallToShow) { call in
            ActiveCallView(call: call) {
                activeCallToShow = nil
            }
            .frame(minWidth: 460, minHeight: 500)
        }
        .onChange(of: appState.openAdminAfterSignIn) { shouldOpen in
            if shouldOpen && appState.isAdmin {
                appState.openAdminAfterSignIn = false
                selectedSection = .admin
            }
        }
        .onChange(of: appState.activeCalls) { calls in
            if activeCallToShow == nil,
               let incoming = calls.first(where: { $0.calleeId == appState.myUid && $0.parsedStatus == .ringing }) {
                activeCallToShow = incoming
            }
        }
    }
}
