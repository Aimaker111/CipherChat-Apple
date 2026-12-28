import SwiftUI

struct ChatsListView: View {
    @EnvironmentObject private var appState: AppState
    @State private var searchQuery = ""
    @State private var selectedPeer: UserProfile?
    @State private var selectedChatId: String?
    var onNewChat: () -> Void

    private var filteredItems: [ChatListItem] {
        let dir = appState.directoryByUid
        let items: [ChatListItem] = appState.chats.compactMap { thread in
            guard let chatId = thread.resolvedId else { return nil }
            let otherUid = thread.participantUids.first(where: { $0 != appState.myUid }) ?? ""
            guard let peer = dir[otherUid] else { return nil }
            let isOutgoing = thread.lastSenderId == appState.myUid
            let preview = appState.chatRepo.previewForThread(thread, myUid: appState.myUid)
            return ChatListItem(
                chatId: chatId,
                peerProfile: peer,
                previewText: preview.text,
                lastMessageAt: thread.lastMessageAt?.dateValue(),
                isOutgoing: isOutgoing,
                messageType: thread.parsedLastMessageType,
                decryptionFailure: preview.failure
            )
        }
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return items }
        return items.filter {
            $0.peerProfile.displayName.lowercased().contains(q) ||
            $0.previewText.lowercased().contains(q)
        }
    }

    var body: some View {
        let theme = appState.theme
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(alignment: .top, spacing: 12) {
                        CipherHeading(eyebrow: "CipherChat", title: "Direct messages", subtitle: "Your private conversations", theme: theme)
                        Button(action: onNewChat) {
                            CipherIcon(name: "square-pen", size: 21)
                                .foregroundColor(theme.onPrimary)
                                .frame(width: 48, height: 48)
                                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(theme.accentGradient))
                        }
                        .buttonStyle(CipherPressStyle())
                        .accessibilityLabel("New chat")
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 12)

                    HStack(spacing: 10) {
                        CipherIcon(name: "search", size: 19).foregroundColor(theme.onSurfaceVariant)
                        TextField("Search conversations", text: $searchQuery)
                            .foregroundColor(theme.onSurface)
                    }
                    .padding(.horizontal, 15)
                    .frame(minHeight: 48)
                    .background(Capsule().fill(theme.cardSurface))
                    .overlay(Capsule().strokeBorder(theme.divider, lineWidth: 1))
                    .padding(.horizontal, 18)

                    switch appState.chatsState {
                    case .idle, .loading:
                        VStack(spacing: 12) {
                            CipherLoadingView(title: "Loading conversations", theme: theme)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 64)

                    case .failed(let message):
                        VStack(spacing: 10) {
                            Image(systemName: "wifi.exclamationmark")
                                .font(.largeTitle)
                                .foregroundColor(.orange)
                            Text("Unable to load chats")
                                .font(.headline)
                                .foregroundColor(theme.onSurface)
                            Text(message)
                                .font(.subheadline)
                                .multilineTextAlignment(.center)
                                .foregroundColor(theme.onSurfaceVariant)
                                .padding(.horizontal, 32)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 64)

                    case .loaded:
                        if filteredItems.isEmpty {
                            VStack(spacing: 14) {
                                Image(systemName: "bubble.left.and.exclamationmark.bubble.right.fill")
                                    .font(.system(size: 44))
                                    .foregroundColor(theme.primary)
                                Text(searchQuery.isEmpty ? "No conversations yet" : "No matching chats")
                                    .font(.headline)
                                    .foregroundColor(theme.onSurface)
                                Text("Tap + to start an encrypted chat with someone in the directory.")
                                    .font(.subheadline)
                                    .multilineTextAlignment(.center)
                                    .foregroundColor(theme.onSurfaceVariant)
                                    .padding(.horizontal, 36)
                                Button("Start New Chat", action: onNewChat)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundColor(theme.onPrimary)
                                    .padding(.horizontal, 20)
                                    .frame(minHeight: 44)
                                    .background(Capsule().fill(theme.accentGradient))
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 64)
                        } else {
                            LazyVStack(spacing: 10) {
                                ForEach(filteredItems) { item in
                                    Button {
                                        selectedChatId = item.chatId
                                        selectedPeer = item.peerProfile
                                    } label: {
                                        HStack(spacing: 12) {
                                            AvatarView(
                                                name: item.peerProfile.displayName,
                                                photoUrl: item.peerProfile.photoUrl,
                                                size: 50,
                                                isOnline: item.peerProfile.isOnline
                                            )
                                            VStack(alignment: .leading, spacing: 4) {
                                                HStack {
                                                    Text(item.peerProfile.displayName)
                                                        .font(.headline)
                                                        .foregroundColor(theme.onSurface)
                                                        .lineLimit(1)
                                                    Spacer()
                                                    if let date = item.lastMessageAt {
                                                        Text(date, style: .time)
                                                            .font(.caption)
                                                            .foregroundColor(theme.onSurfaceVariant)
                                                    }
                                                }
                                                Text(item.previewText)
                                                    .font(.subheadline)
                                                    .foregroundColor(item.decryptionFailure != nil ? .orange : theme.onSurfaceVariant)
                                                    .lineLimit(1)
                                            }
                                        }
                                        .padding(12)
                                        .cipherCard(theme, radius: 18)
                                    }
                                    .buttonStyle(CipherPressStyle())
                                }
                            }
                            .padding(.horizontal, 16)
                        }
                    }
                }
                .padding(.bottom, 20)
            }
            .background(theme.backgroundGradient.ignoresSafeArea())
            .navigationDestination(
                isPresented: Binding(
                    get: { selectedPeer != nil },
                    set: { if !$0 { selectedPeer = nil; selectedChatId = nil } }
                )
            ) {
                if let peer = selectedPeer {
                    ChatDetailView(peer: peer, conversationId: selectedChatId)
                }
            }
        }
    }
}

struct NewChatPickerSheet: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var selectedPeer: UserProfile?
    var onSelectPeer: ((UserProfile) -> Void)? = nil

    private var users: [UserProfile] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return appState.directory }
        return appState.directory.filter { $0.displayName.lowercased().contains(q) }
    }

    var body: some View {
        let theme = appState.theme
        NavigationStack {
            Group {
                switch appState.directoryState {
                case .idle, .loading:
                    ProgressView("Loading directory…")
                case .failed(let msg):
                    VStack(spacing: 8) {
                        Image(systemName: "exclamationmark.triangle.fill").foregroundColor(.orange)
                        Text(msg).font(.subheadline).multilineTextAlignment(.center).padding()
                    }
                case .loaded:
                    List {
                        ForEach(users, id: \.safeId) { peer in
                            Button {
                                if let onSelectPeer {
                                    onSelectPeer(peer)
                                    dismiss()
                                } else {
                                    selectedPeer = peer
                                }
                            } label: {
                                HStack(spacing: 12) {
                                    AvatarView(name: peer.displayName, photoUrl: peer.photoUrl, size: 42, isOnline: peer.isOnline)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(peer.displayName)
                                            .font(.headline)
                                            .foregroundColor(theme.onSurface)
                                        Text(peer.isOnline ? "Online" : (peer.bio ?? "Verified CipherChat user"))
                                            .font(.caption)
                                            .foregroundColor(peer.isOnline ? .green : theme.onSurfaceVariant)
                                            .lineLimit(1)
                                    }
                                }
                            }
                            .listRowBackground(theme.cardSurface)
                            .listRowSeparatorTint(theme.divider)
                        }
                    }
                    .scrollContentBackground(.hidden)
                }
            }
            .background(theme.backgroundGradient.ignoresSafeArea())
            .searchable(text: $query, prompt: "Search verified users")
            .navigationTitle("New Chat")
            .inlineNavTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
            .navigationDestination(
                isPresented: Binding(
                    get: { selectedPeer != nil },
                    set: { if !$0 { selectedPeer = nil } }
                )
            ) {
                if let peer = selectedPeer {
                    ChatDetailView(peer: peer)
                }
            }
        }
        .desktopSheetFrame(minWidth: 460, minHeight: 500)
    }
}
