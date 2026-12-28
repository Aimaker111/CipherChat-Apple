import SwiftUI
import FirebaseFirestore

struct ChatDetailView: View {
    let peer: UserProfile
    var conversationId: String? = nil

    @EnvironmentObject private var appState: AppState
    @State private var messagesState: LoadState<[DecryptedChatMessage]> = .loading
    @State private var pinnedMessageId: String?
    @State private var draft = ""
    @State private var replyTo: DecryptedChatMessage?
    @State private var messageListener: ListenerRegistration?
    @State private var threadListener: ListenerRegistration?
    @State private var actionError: String?
    @State private var isSending = false
    @State private var pendingMessages: [String: DecryptedChatMessage] = [:]
    @State private var lastLoadedMessages: [DecryptedChatMessage] = []

    private var chatId: String {
        if let conversationId, !conversationId.isEmpty { return conversationId }
        return appState.chats.first {
            $0.participantUids.contains(appState.myUid) && $0.participantUids.contains(peer.safeId)
        }?.resolvedId ?? ChatRepository.deterministicChatId(appState.myUid, peer.safeId)
    }

    private var messages: [DecryptedChatMessage] {
        let received = (messagesState.value ?? lastLoadedMessages).map { message in
            if message.decryptionFailure != nil, let local = pendingMessages[message.id] {
                return local
            }
            return message
        }
        let ids = Set(received.map(\.id))
        return received + pendingMessages.values.filter { !ids.contains($0.id) }.sorted {
            ($0.createdAt ?? .distantPast) < ($1.createdAt ?? .distantPast)
        }
    }

    private var pinnedMessage: DecryptedChatMessage? {
        guard let pinnedMessageId, !pinnedMessageId.isEmpty else { return nil }
        return messages.first { $0.id == pinnedMessageId }
    }

    var body: some View {
        let theme = appState.theme
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                AvatarView(name: peer.displayName, photoUrl: peer.photoUrl, size: 42, isOnline: peer.isOnline)
                VStack(alignment: .leading, spacing: 3) {
                    Text(peer.displayName).font(.headline).foregroundColor(theme.onSurface)
                    Text(peer.isOnline ? "Online" : "Encrypted conversation")
                        .font(.caption).foregroundColor(theme.onSurfaceVariant)
                }
                Spacer()
                CipherIcon(name: "shield-check", size: 20)
                    .foregroundColor(theme.primary)
                    .accessibilityLabel("Encrypted conversation")
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(theme.surface)
            Divider().overlay(theme.divider)
            if let pinned = pinnedMessage {
                HStack(spacing: 10) {
                    CipherIcon(name: "pin", size: 14)
                        .foregroundColor(theme.primary)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Pinned message")
                            .font(.caption2.weight(.bold))
                            .foregroundColor(theme.primary)
                        Text(pinned.text)
                            .font(.caption)
                            .foregroundColor(theme.onSurface)
                            .lineLimit(1)
                    }
                    Spacer()
                    Button("Unpin") {
                        Task {
                            do {
                                try await appState.chatRepo.pinMessage(chatId: chatId, messageId: nil, byUid: appState.myUid)
                            } catch {
                                actionError = FirestoreSchema.userReadableError(error)
                            }
                        }
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundColor(theme.primary)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(theme.surface2)
            }

            if !messages.isEmpty {
                if case .failed(let msg) = messagesState {
                    HStack {
                        Text(msg).font(.caption).foregroundColor(theme.onSurfaceVariant)
                        Spacer()
                        Button("Retry") { attachListeners() }.buttonStyle(.borderless)
                    }
                    .padding(8)
                }
                messageHistory
            } else {
                switch messagesState {
                case .idle, .loading:
                    Spacer()
                    CipherLoadingView(title: "Loading messages", theme: theme)
                    Spacer()
                case .failed(let msg):
                    Spacer()
                    VStack(spacing: 8) {
                        Image(systemName: "exclamationmark.triangle.fill").foregroundColor(.orange)
                        Text(msg)
                            .font(.subheadline)
                            .multilineTextAlignment(.center)
                            .foregroundColor(theme.onSurfaceVariant)
                            .padding(.horizontal, 28)
                        Button("Retry") { attachListeners() }.buttonStyle(.bordered)
                    }
                    Spacer()
                case .loaded:
                    Spacer()
                    Text("No messages in this conversation yet.")
                        .font(.subheadline)
                        .foregroundColor(theme.onSurfaceVariant)
                        .padding()
                    Spacer()
                }
            }

            if let actionError {
                HStack {
                    Text(actionError)
                        .font(.caption)
                        .foregroundColor(.white)
                    Spacer()
                    Button("Dismiss") { self.actionError = nil }
                        .font(.caption.weight(.bold))
                        .foregroundColor(.white)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Color.red.opacity(0.92))
            }

            if let replyTo {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Replying to \(replyTo.senderName)")
                            .font(.caption.weight(.bold))
                            .foregroundColor(theme.primary)
                        Text(replyTo.text)
                            .font(.caption)
                            .foregroundColor(theme.onSurfaceVariant)
                            .lineLimit(1)
                    }
                    Spacer()
                    Button { self.replyTo = nil } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(theme.onSurfaceVariant)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(theme.surface2)
            }

            HStack(spacing: 10) {
                TextField("Encrypted message...", text: $draft, axis: .vertical)
                    .lineLimit(1...4)
                    .foregroundColor(theme.onSurface)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(RoundedRectangle(cornerRadius: 22).fill(theme.cardSurface))
                    .overlay(RoundedRectangle(cornerRadius: 22).stroke(theme.divider, lineWidth: 1))

                Button {
                    Task { await send() }
                } label: {
                    if isSending {
                        ProgressView().tint(theme.onPrimary)
                            .frame(width: 46, height: 46)
                    } else {
                        CipherIcon(name: "send", size: 19)
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundColor(theme.onPrimary)
                            .frame(width: 46, height: 46)
                    }
                }
                .background(Circle().fill(theme.accentGradient))
                .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isSending)
                .buttonStyle(CipherPressStyle())
                .macCommandReturnShortcut()
                .accessibilityIdentifier("send_message_button")
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(theme.surface)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(theme.backgroundGradient)
        .navigationTitle(peer.displayName)
        .inlineNavTitle()
        .cipherHideTabBarInDetail()
        .onAppear { attachListeners() }
        .onChange(of: peer.safeId) { _ in
            replyTo = nil
            draft = ""
            actionError = nil
            lastLoadedMessages = []
            pendingMessages = [:]
            attachListeners()
        }
        .onDisappear { detachListeners() }
    }

    private var messageHistory: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 12) {
                    ForEach(messages) { msg in
                        messageBubble(msg)
                            .id(msg.id)
                            .contextMenu {
                                if !msg.deletedForEveryone {
                                    Button { replyTo = msg } label: {
                                        Label("Reply", systemImage: "arrowshape.turn.up.left")
                                    }
                                    Button {
                                        let nextPin: String? = (pinnedMessageId == msg.id) ? nil : msg.id
                                        Task {
                                            do {
                                                try await appState.chatRepo.pinMessage(chatId: chatId, messageId: nextPin, byUid: appState.myUid)
                                            } catch {
                                                actionError = FirestoreSchema.userReadableError(error)
                                            }
                                        }
                                    } label: {
                                        Label(pinnedMessageId == msg.id ? "Unpin" : "Pin", systemImage: pinnedMessageId == msg.id ? "pin.slash" : "pin")
                                    }
                                    Button(role: .destructive) {
                                        Task {
                                            do {
                                                try await appState.chatRepo.deleteForMe(chatId: chatId, messageId: msg.id, myUid: appState.myUid)
                                            } catch {
                                                actionError = FirestoreSchema.userReadableError(error)
                                            }
                                        }
                                    } label: {
                                        Label("Delete for me", systemImage: "trash")
                                    }
                                    if msg.isOutgoing {
                                        Button(role: .destructive) {
                                            Task {
                                                do {
                                                    try await appState.chatRepo.deleteForEveryone(
                                                        chatId: chatId,
                                                        messageId: msg.id,
                                                        senderUid: msg.senderId,
                                                        myUid: appState.myUid
                                                    )
                                                } catch {
                                                    actionError = FirestoreSchema.userReadableError(error)
                                                }
                                            }
                                        } label: {
                                            Label("Delete for everyone", systemImage: "trash.fill")
                                        }
                                    }
                                }
                            }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .onAppear {
                if let lastId = messages.last?.id { proxy.scrollTo(lastId, anchor: .bottom) }
            }
            .onChange(of: messages.count) { _ in
                if let lastId = messages.last?.id {
                    withAnimation { proxy.scrollTo(lastId, anchor: .bottom) }
                }
            }
        }
    }

    private func attachListeners() {
        detachListeners()
        messagesState = .loading
        threadListener = appState.chatRepo.listenChatThread(chatId: chatId) { state in
            if case .loaded(let thread) = state {
                let pin = thread?.pinnedMessageId
                pinnedMessageId = (pin?.isEmpty == false) ? pin : nil
            }
        }
        messageListener = appState.chatRepo.listenMessages(
            chatId: chatId,
            myUid: appState.myUid,
            peerName: peer.displayName,
            peerUid: peer.safeId,
            pinnedMessageId: pinnedMessageId
        ) { state in
            messagesState = state
            if case .loaded(let items) = state {
                lastLoadedMessages = items
                for item in items where item.decryptionFailure == nil {
                    pendingMessages.removeValue(forKey: item.id)
                }
            }
        }
    }

    private func detachListeners() {
        messageListener?.remove()
        messageListener = nil
        threadListener?.remove()
        threadListener = nil
    }

    private func messageBubble(_ msg: DecryptedChatMessage) -> some View {
        let theme = appState.theme
        return HStack {
            if msg.isOutgoing { Spacer(minLength: 48) }
            VStack(alignment: .leading, spacing: 4) {
                if let replyText = msg.replyToText, !replyText.isEmpty {
                    Text("\(msg.replyToSenderName ?? "Reply"): \(replyText)")
                        .font(.caption2)
                        .lineLimit(1)
                        .foregroundColor(msg.isOutgoing ? theme.bubbleSentMeta : theme.onSurfaceVariant)
                        .padding(6)
                        .background(RoundedRectangle(cornerRadius: 8).fill(Color.black.opacity(0.12)))
                }

                Text(msg.text)
                    .font(msg.deletedForEveryone || msg.decryptionFailure != nil ? .body.italic() : .body)
                    .foregroundColor(
                        msg.decryptionFailure != nil
                            ? .orange
                            : (msg.isOutgoing ? theme.bubbleSentText : theme.bubbleReceivedText)
                    )

                HStack(spacing: 4) {
                    if pinnedMessageId == msg.id {
                        CipherIcon(name: "pin", size: 14)
                            .font(.caption2)
                            .foregroundColor(msg.isOutgoing ? theme.bubbleSentMeta : theme.primary)
                    }
                    Spacer(minLength: 0)
                    if let date = msg.createdAt {
                        Text(date, style: .time)
                            .font(.caption2)
                            .foregroundColor(msg.isOutgoing ? theme.bubbleSentMeta : theme.bubbleReceivedMeta)
                    }
                    if msg.isPending {
                        Image(systemName: "clock")
                            .font(.caption2)
                            .foregroundColor(theme.bubbleSentMeta)
                            .accessibilityLabel("Sending")
                    } else if msg.isOutgoing && !msg.deletedForEveryone && msg.decryptionFailure == nil {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.caption2)
                            .foregroundColor(theme.bubbleSentMeta)
                    }
                }
            }
            .padding(.horizontal, 15)
            .padding(.vertical, 10)
            .background(
                Group {
                    if msg.isOutgoing {
                        RoundedRectangle(cornerRadius: 18, style: .continuous).fill(theme.sentBubbleGradient)
                    } else {
                        RoundedRectangle(cornerRadius: 18, style: .continuous).fill(theme.bubbleReceived)
                    }
                }
            )
            if !msg.isOutgoing { Spacer(minLength: 48) }
        }
    }

    private func send() async {
        let textToSend = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !textToSend.isEmpty, !isSending else { return }
        let reply = replyTo
        let messageId = UUID().uuidString
        let conversationId = chatId
        actionError = nil
        isSending = true
        pendingMessages[messageId] = DecryptedChatMessage(
            id: messageId, senderId: appState.myUid, senderName: "You", text: textToSend,
            messageType: .text, createdAt: Date(), isOutgoing: true,
            replyToMessageId: reply?.id, replyToSenderName: reply?.senderName,
            replyToText: reply?.text, isPending: true
        )
        draft = ""
        replyTo = nil
        do {
            try await appState.chatRepo.sendMessage(myUid: appState.myUid, peer: peer, text: textToSend,
                                                    replyTo: reply, chatId: conversationId, messageId: messageId)
            pendingMessages[messageId]?.isPending = false
        } catch {
            pendingMessages.removeValue(forKey: messageId)
            if draft.isEmpty { draft = textToSend; replyTo = reply }
            actionError = FirestoreSchema.userReadableError(error)
        }
        isSending = false
    }
}
