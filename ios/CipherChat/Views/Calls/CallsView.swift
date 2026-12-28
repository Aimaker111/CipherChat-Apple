import SwiftUI

struct CallsView: View {
    @EnvironmentObject private var appState: AppState
    @State private var history: [RecentCallEntry] = []
    @State private var showPicker = false
    @State private var pendingCallType: CallType = .voice
    @State private var errorMessage: String?
    var onStartCall: (ActiveCall) -> Void

    var body: some View {
        let theme = appState.theme
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    CipherHeading(eyebrow: "Activity", title: "Calls",
                                  subtitle: "Call invitations and signaling history", theme: theme)
                    .padding(.horizontal, 16)
                    .padding(.top, 8)

                    if let error = errorMessage ?? appState.callsState.errorMessage {
                        Text(error)
                            .font(.caption)
                            .foregroundColor(.white)
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(RoundedRectangle(cornerRadius: 12).fill(Color.red.opacity(0.9)))
                            .padding(.horizontal, 16)
                    }

                    HStack(spacing: 12) {
                        quickAction(icon: "phone.fill", title: "Voice Signal") {
                            pendingCallType = .voice
                            showPicker = true
                        }
                        quickAction(icon: "video.fill", title: "Video Signal") {
                            pendingCallType = .video
                            showPicker = true
                        }
                        quickAction(icon: "rectangle.inset.filled.and.person.filled", title: "Screen Signal") {
                            pendingCallType = .screen
                            showPicker = true
                        }
                    }
                    .padding(.horizontal, 16)

                    Text("Recent Signaling Log")
                        .font(.headline)
                        .foregroundColor(theme.onSurface)
                        .padding(.horizontal, 16)

                    if history.isEmpty {
                        Text("No recent call invites yet. Ephemeral invites are removed from Firestore when ended or after 60 seconds.")
                            .font(.subheadline)
                            .foregroundColor(theme.onSurfaceVariant)
                            .padding(16)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .cipherCard(theme, radius: 16)
                            .padding(.horizontal, 16)
                    } else {
                        LazyVStack(spacing: 10) {
                            ForEach(history) { item in
                                HStack(spacing: 12) {
                                    AvatarView(name: item.peerName, photoUrl: nil, size: 46)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(item.peerName)
                                            .font(.headline)
                                            .foregroundColor(theme.onSurface)
                                        Text("\(item.isOutgoing ? "Outgoing" : "Incoming") • \(item.callType.capitalized) Signal • \(item.timestamp.formatted(date: .abbreviated, time: .shortened))")
                                            .font(.caption)
                                            .foregroundColor(theme.onSurfaceVariant)
                                    }
                                    Spacer()
                                }
                                .padding(12)
                                .cipherCard(theme, radius: 16)
                                .padding(.horizontal, 16)
                            }
                        }
                    }
                }
                .padding(.bottom, 20)
            }
            .background(theme.backgroundGradient.ignoresSafeArea())
            .onAppear { history = appState.callRepo.loadHistory() }
            .sheet(isPresented: $showPicker) {
                NavigationStack {
                    List(appState.directory, id: \.safeId) { peer in
                        Button {
                            guard let me = appState.currentProfile else { return }
                            showPicker = false
                            errorMessage = nil
                            Task {
                                do {
                                    let call = try await appState.callRepo.startCall(caller: me, callee: peer, callType: pendingCallType)
                                    history = appState.callRepo.loadHistory()
                                    onStartCall(call)
                                } catch {
                                    errorMessage = FirestoreSchema.userReadableError(error)
                                }
                            }
                        } label: {
                            HStack(spacing: 12) {
                                AvatarView(name: peer.displayName, photoUrl: peer.photoUrl, size: 42, isOnline: peer.isOnline)
                                Text(peer.displayName)
                            }
                        }
                    }
                    .navigationTitle("Send \(pendingCallType.displayLabel)")
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Close") { showPicker = false }
                        }
                    }
                }
                .desktopSheetFrame(minWidth: 420, minHeight: 420)
            }
        }
    }

    private func quickAction(icon: String, title: String, action: @escaping () -> Void) -> some View {
        let theme = appState.theme
        return Button(action: action) {
            VStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.title3.weight(.semibold))
                    .foregroundColor(theme.primary)
                    .frame(width: 52, height: 52)
                    .background(Circle().fill(theme.activePill))
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundColor(theme.onSurface)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .cipherCard(theme, radius: 16)
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(theme.divider, lineWidth: 1))
        }
        .buttonStyle(CipherPressStyle())
    }
}
