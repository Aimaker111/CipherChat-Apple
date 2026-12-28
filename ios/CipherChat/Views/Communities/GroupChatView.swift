import SwiftUI
import FirebaseFirestore

struct GroupChatView: View {
    let group: GroupChat
    @EnvironmentObject private var appState: AppState
    @State private var messagesState: LoadState<[DecryptedChatMessage]> = .loading
    @State private var draft = ""
    @State private var listener: ListenerRegistration?
    @State private var errorText: String?
    @State private var isSending = false

    private var canSend: Bool {
        !group.updatesChannel || group.adminUids.contains(appState.myUid)
    }

    private var messages: [DecryptedChatMessage] {
        messagesState.value ?? []
    }

    var body: some View {
        let theme = appState.theme
        VStack(spacing: 0) {
            switch messagesState {
            case .idle, .loading:
                Spacer()
                CipherLoadingView(title: "Loading group messages", theme: theme)
                Spacer()
            case .failed(let msg):
                Spacer()
                Text(msg)
                    .font(.subheadline)
                    .foregroundColor(.orange)
                    .padding()
                Spacer()
            case .loaded:
                ScrollView {
                    LazyVStack(spacing: 12) {
                        ForEach(messages) { msg in
                            HStack {
                                if msg.isOutgoing { Spacer(minLength: 48) }
                                VStack(alignment: .leading, spacing: 3) {
                                    if !msg.isOutgoing {
                                        Text(msg.senderName)
                                            .font(.caption2.weight(.bold))
                                            .foregroundColor(theme.primary)
                                    }
                                    Text(msg.text)
                                        .font(msg.decryptionFailure != nil ? .body.italic() : .body)
                                        .foregroundColor(
                                            msg.decryptionFailure != nil
                                                ? .orange
                                                : (msg.isOutgoing ? theme.bubbleSentText : theme.bubbleReceivedText)
                                        )
                                    if let date = msg.createdAt {
                                        Text(date, style: .time)
                                            .font(.caption2)
                                            .foregroundColor(msg.isOutgoing ? theme.bubbleSentMeta : theme.bubbleReceivedMeta)
                                    }
                                }
                                .padding(.horizontal, 15)
                                .padding(.vertical, 10)
                                .background(
                                    Group {
                                        if msg.isOutgoing {
                                            RoundedRectangle(cornerRadius: 16).fill(theme.sentBubbleGradient)
                                        } else {
                                            RoundedRectangle(cornerRadius: 16).fill(theme.bubbleReceived)
                                        }
                                    }
                                )
                                if !msg.isOutgoing { Spacer(minLength: 48) }
                            }
                        }
                    }
                    .padding(14)
                }
            }

            if let errorText {
                HStack {
                    Text(errorText)
                        .font(.caption)
                        .foregroundColor(.white)
                    Spacer()
                    Button("Dismiss") { self.errorText = nil }
                        .font(.caption.weight(.bold))
                        .foregroundColor(.white)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Color.red.opacity(0.92))
            }

            if canSend {
                HStack(spacing: 10) {
                    TextField(group.updatesChannel ? "Post announcement..." : "Message group...", text: $draft)
                        .foregroundColor(theme.onSurface)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(Capsule().fill(theme.cardSurface))
                        .overlay(Capsule().stroke(theme.divider, lineWidth: 1))
                    Button {
                        Task { await send() }
                    } label: {
                        if isSending {
                            ProgressView().tint(theme.onPrimary)
                                .frame(width: 44, height: 44)
                        } else {
                            CipherIcon(name: "send", size: 18)
                                .foregroundColor(theme.onPrimary)
                                .frame(width: 44, height: 44)
                        }
                    }
                    .background(Circle().fill(theme.accentGradient))
                    .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isSending)
                    .macCommandReturnShortcut()
                }
                .padding(12)
                .background(theme.surface)
            } else {
                Text("Only community admins can send announcements here.")
                    .font(.caption)
                    .foregroundColor(theme.onSurfaceVariant)
                    .padding(12)
                    .frame(maxWidth: .infinity)
                    .background(theme.surface)
            }
        }
        .background(theme.backgroundGradient.ignoresSafeArea())
        .navigationTitle(group.name)
        .inlineNavTitle()
        .onAppear { attachListener() }
        .onChange(of: group.resolvedId) { _ in
            draft = ""
            errorText = nil
            attachListener()
        }
        .onDisappear {
            listener?.remove()
            listener = nil
        }
    }

    private func attachListener() {
        listener?.remove()
        listener = nil
        guard let groupId = group.resolvedId else {
            messagesState = .failed("Invalid group ID.")
            return
        }
        messagesState = .loading
        listener = appState.groupRepo.listenGroupMessages(groupId: groupId, myUid: appState.myUid) { state in
            messagesState = state
        }
    }

    private func send() async {
        guard let sender = appState.currentProfile else { return }
        errorText = nil
        isSending = true
        do {
            try await appState.groupRepo.sendGroupMessage(
                group: group,
                sender: sender,
                membersByUid: appState.directoryByUid,
                text: draft
            )
            draft = ""
        } catch {
            // Keep draft intact for retry.
            errorText = FirestoreSchema.userReadableError(error)
        }
        isSending = false
    }
}
