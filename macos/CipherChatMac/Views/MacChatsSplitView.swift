import SwiftUI

struct MacChatsSplitView: View {
    @EnvironmentObject private var appState: AppState
    @Binding var triggerNewChat: Bool
    @State private var searchQuery = ""
    @State private var selectedPeer: UserProfile?
    @State private var selectedChatId: String?
    @State private var showNewChatSheet = false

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
        HSplitView {
            // Left thread list column
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    CipherIcon(name: "search", size: 18)
                        .foregroundColor(theme.onSurfaceVariant)
                    TextField("Search chats", text: $searchQuery)
                        .textFieldStyle(.plain)
                        .foregroundColor(theme.onSurface)
                    Button {
                        showNewChatSheet = true
                    } label: {
                        CipherIcon(name: "square-pen", size: 19)
                            .foregroundColor(theme.primary)
                    }
                    .buttonStyle(CipherPressStyle())
                    .help("New Encrypted Chat (⌘N)")
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(theme.surface2)

                Divider()

                switch appState.chatsState {
                case .idle, .loading:
                    Spacer()
                    ProgressView("Loading encrypted chats…")
                        .tint(theme.primary)
                    Spacer()

                case .failed(let message):
                    Spacer()
                    VStack(spacing: 8) {
                        Image(systemName: "wifi.exclamationmark")
                            .font(.title)
                            .foregroundColor(.orange)
                        Text(message)
                            .font(.caption)
                            .multilineTextAlignment(.center)
                            .foregroundColor(theme.onSurfaceVariant)
                            .padding(.horizontal, 16)
                    }
                    Spacer()

                case .loaded:
                    if filteredItems.isEmpty {
                        Spacer()
                        VStack(spacing: 12) {
                            Image(systemName: "bubble.left.and.bubble.right")
                                .font(.system(size: 32))
                                .foregroundColor(theme.onSurfaceVariant)
                            Text(searchQuery.isEmpty ? "No conversations yet" : "No matching chats")
                                .font(.subheadline.weight(.medium))
                                .foregroundColor(theme.onSurface)
                            Button("Start New Chat") { showNewChatSheet = true }
                                .buttonStyle(.borderedProminent)
                                .tint(theme.primary)
                        }
                        .padding(20)
                        Spacer()
                    } else {
                        List {
                            ForEach(filteredItems) { item in
                            Button {
                                selectedChatId = item.chatId
                                selectedPeer = item.peerProfile
                            } label: {
                                HStack(spacing: 10) {
                                    AvatarView(
                                        name: item.peerProfile.displayName,
                                        photoUrl: item.peerProfile.photoUrl,
                                        size: 40,
                                        isOnline: item.peerProfile.isOnline
                                    )
                                    VStack(alignment: .leading, spacing: 3) {
                                        HStack {
                                            Text(item.peerProfile.displayName)
                                                .font(.subheadline.weight(.semibold))
                                                .foregroundColor(theme.onSurface)
                                                .lineLimit(1)
                                            Spacer()
                                            if let date = item.lastMessageAt {
                                                Text(date, style: .time)
                                                    .font(.caption2)
                                                    .foregroundColor(theme.onSurfaceVariant)
                                            }
                                        }
                                        Text(item.previewText)
                                            .font(.caption)
                                            .foregroundColor(item.decryptionFailure != nil ? .orange : theme.onSurfaceVariant)
                                            .lineLimit(1)
                                    }
                                }
                                .padding(.vertical, 4)
                                .padding(.horizontal, 6)
                                .background(
                                    RoundedRectangle(cornerRadius: 10)
                                        .fill(selectedPeer?.safeId == item.peerProfile.safeId ? theme.activePill : Color.clear)
                                )
                            }
                            .buttonStyle(CipherPressStyle())
                            .tag(item.peerProfile.safeId)
                            .listRowBackground(Color.clear)
                            }
                        }
                        .listStyle(.plain)
                        .scrollContentBackground(.hidden)
                    }
                }
            }
            .frame(minWidth: 260, idealWidth: 300, maxWidth: 380)
            .background(theme.surface)

            // Right live conversation detail pane
            Group {
                if let peer = selectedPeer {
                    ChatDetailView(peer: peer, conversationId: selectedChatId)
                        .id(selectedChatId ?? peer.safeId)
                } else {
                    VStack(spacing: 14) {
                        CipherIcon(name: "shield-check", size: 36)
                            .font(.system(size: 48))
                            .foregroundColor(theme.primary.opacity(0.75))
                        Text("Select a conversation")
                            .font(.title3.weight(.semibold))
                            .foregroundColor(theme.onSurface)
                        Text("Choose an encrypted thread on the left or press ⌘N to start a new chat.")
                            .font(.subheadline)
                            .foregroundColor(theme.onSurfaceVariant)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: 320)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(theme.backgroundGradient)
                }
            }
            .frame(minWidth: 420, maxWidth: .infinity, maxHeight: .infinity)
        }
        .sheet(isPresented: $showNewChatSheet) {
            NewChatPickerSheet { peer in
                selectedChatId = nil
                selectedPeer = peer
            }
        }
        .onChange(of: triggerNewChat) { shouldOpen in
            if shouldOpen {
                showNewChatSheet = true
                triggerNewChat = false
            }
        }
    }
}
