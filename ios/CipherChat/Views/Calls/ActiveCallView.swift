import SwiftUI

/// Signaling-only call invite screen.
/// Real audio, camera, speaker, and screen-share media transport (WebRTC) are not implemented yet,
/// so fake media toggle buttons are intentionally omitted.
struct ActiveCallView: View {
    let call: ActiveCall
    var onDismiss: () -> Void

    @EnvironmentObject private var appState: AppState
    @State private var answered = false
    @State private var statusError: String?
    @State private var isBusy = false

    private var peerName: String {
        call.callerId == appState.myUid ? call.calleeName : call.callerName
    }

    private var isIncomingRinging: Bool {
        call.calleeId == appState.myUid && call.parsedStatus == .ringing && !answered
    }

    var body: some View {
        let theme = appState.theme
        ZStack {
            theme.backgroundGradient.ignoresSafeArea()

            VStack(spacing: 24) {
                HStack(spacing: 8) {
                    CipherIcon(name: "phone", size: 16)
                    Text("Call invitation").font(.subheadline.weight(.semibold))
                }
                .foregroundColor(theme.primary)
                .padding(.top, 24)
                Spacer()

                AvatarView(name: peerName, photoUrl: nil, size: 112)
                    .padding(12)
                    .background(Circle().fill(theme.cardSurface))
                    .overlay(Circle().strokeBorder(theme.divider, lineWidth: 1))

                VStack(spacing: 8) {
                    Text(peerName)
                        .font(.largeTitle.weight(.bold))
                        .foregroundColor(theme.onSurface)
                    Text(isIncomingRinging ? "Incoming \(call.parsedCallType.displayLabel)" : (answered || call.parsedStatus == .active ? "Connected (Signaling Only)" : "Ringing (Signaling Only)…"))
                        .font(.subheadline.weight(.medium))
                        .foregroundColor(theme.onSurfaceVariant)
                    Text("Live audio/video media transport (WebRTC) is not enabled in this build.")
                        .font(.caption)
                        .multilineTextAlignment(.center)
                        .foregroundColor(theme.onSurfaceVariant)
                        .padding(.horizontal, 32)
                }
                .padding(22)
                .frame(maxWidth: 400)
                .cipherCard(theme)
                .padding(.horizontal, 20)

                if let statusError {
                    Text(statusError)
                        .font(.caption)
                        .foregroundColor(.white)
                        .padding(10)
                        .background(RoundedRectangle(cornerRadius: 10).fill(Color.red.opacity(0.9)))
                        .padding(.horizontal, 24)
                }

                Spacer()

                if isIncomingRinging {
                    HStack(spacing: 48) {
                        callCircle(icon: "phone.down.fill", color: .red, label: "Decline") {
                            Task { await endCall() }
                        }
                        callCircle(icon: "phone.fill", color: .green, label: "Accept Signal") {
                            Task { await answerCall() }
                        }
                    }
                    .disabled(isBusy)
                } else {
                    callCircle(icon: "phone.down.fill", color: .red, label: "End & Clear") {
                        Task { await endCall() }
                    }
                    .disabled(isBusy)
                }
            }
            .padding(.bottom, 48)
        }
        .buttonStyle(CipherPressStyle())
    }

    private func answerCall() async {
        guard let callId = call.resolvedId else { return }
        isBusy = true
        statusError = nil
        do {
            try await appState.callRepo.answerCall(callId: callId)
            answered = true
        } catch {
            statusError = FirestoreSchema.userReadableError(error)
        }
        isBusy = false
    }

    private func endCall() async {
        isBusy = true
        if let callId = call.resolvedId {
            await appState.callRepo.endAndDeleteCall(callId: callId, myUid: appState.myUid)
        }
        isBusy = false
        onDismiss()
    }

    private func callCircle(icon: String, color: Color, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.title2.weight(.semibold))
                    .foregroundColor(.white)
                    .frame(width: 64, height: 64)
                    .background(Circle().fill(color))
                Text(label)
                    .font(.caption)
                    .foregroundColor(appState.theme.onSurfaceVariant)
            }
        }
        .accessibilityLabel(label)
    }
}
