import SwiftUI

struct MainTabView: View {
    @EnvironmentObject private var appState: AppState
    @State private var selectedTab = 0
    @State private var showNewChat = false
    @State private var activeCallToShow: ActiveCall?

    var body: some View {
        TabView(selection: $selectedTab) {
            ChatsListView(onNewChat: { showNewChat = true })
                .tabItem { Label { Text("Chats") } icon: { Image("lucide-messages-square").renderingMode(.template) } }
                .tag(0)
            CommunitiesView()
                .tabItem { Label { Text("Communities") } icon: { Image("lucide-users-round").renderingMode(.template) } }
                .tag(1)
            CallsView(onStartCall: { activeCallToShow = $0 })
                .tabItem { Label { Text("Calls") } icon: { Image("lucide-phone").renderingMode(.template) } }
                .tag(2)
            SettingsView()
                .tabItem { Label { Text("Settings") } icon: { Image("lucide-settings-2").renderingMode(.template) } }
                .tag(3)
        }
        .tint(appState.theme.primary)
        .toolbarBackground(appState.theme.surface, for: .tabBar)
        .toolbarBackground(.visible, for: .tabBar)
        .sheet(isPresented: $showNewChat) { NewChatPickerSheet() }
        .fullScreenCover(item: $activeCallToShow) { call in
            ActiveCallView(call: call) { activeCallToShow = nil }
        }
        .onChange(of: appState.openAdminAfterSignIn) { shouldOpen in
            if shouldOpen && appState.isAdmin { selectedTab = 3 }
        }
        .onChange(of: appState.activeCalls) { calls in
            if activeCallToShow == nil,
               let incoming = calls.first(where: { $0.calleeId == appState.myUid && $0.parsedStatus == .ringing }) {
                activeCallToShow = incoming
            }
        }
    }
}
