import Foundation
import FirebaseFirestore

/// Signaling-only ephemeral call repository.
/// NOTE: Real WebRTC audio/video/screen media transport is NOT implemented yet.
/// Firestore stores only temporary call invites which are deleted on end/timeout.
@MainActor
final class CallRepository {
    private lazy var db = FirestoreProvider.db
    private let historyKey = "cipherchat_recent_calls_v2"

    func listenIncomingCalls(
        for myUid: String,
        onChange: @escaping (LoadState<[ActiveCall]>) -> Void
    ) -> ListenerRegistration {
        db.collection(FirestoreSchema.Collections.calls)
            .whereField(FirestoreSchema.Fields.participantUids, arrayContains: myUid)
            .addSnapshotListener { [weak self] snap, error in
                Task { @MainActor in
                    if let error {
                        onChange(.failed(FirestoreSchema.userReadableError(error)))
                        return
                    }
                    guard let snap else {
                        onChange(.failed("Call signaling unavailable."))
                        return
                    }
                    let now = Date()
                    var active: [ActiveCall] = []
                    for doc in snap.documents {
                        guard let call = try? doc.data(as: ActiveCall.self),
                              let callId = call.resolvedId else { continue }
                        if call.parsedStatus == .ended { continue }

                        // Auto-clean abandoned ringing invites older than timeout.
                        if call.parsedStatus == .ringing,
                           let created = call.createdAt?.dateValue(),
                           now.timeIntervalSince(created) > FirestoreSchema.Limits.staleRingingTimeoutSeconds {
                            if call.participantUids.contains(myUid) {
                                Task { await self?.endAndDeleteCall(callId: callId, myUid: myUid) }
                            }
                            continue
                        }
                        active.append(call)
                    }
                    onChange(.loaded(active))
                }
            }
    }

    func startCall(caller: UserProfile, callee: UserProfile, callType: CallType) async throws -> ActiveCall {
        guard let callerUid = caller.resolvedId, let calleeUid = callee.resolvedId, callerUid != calleeUid else {
            throw NSError(domain: "CipherChatCall", code: 400, userInfo: [NSLocalizedDescriptionKey: "Invalid call participants."])
        }
        let ref = db.collection(FirestoreSchema.Collections.calls).document()
        let participants = [callerUid, calleeUid].sorted()
        try await ref.setData([
            FirestoreSchema.Fields.callerId: callerUid,
            FirestoreSchema.Fields.calleeId: calleeUid,
            FirestoreSchema.Fields.callerName: String(caller.displayName.prefix(FirestoreSchema.Limits.maxDisplayName)),
            FirestoreSchema.Fields.calleeName: String(callee.displayName.prefix(FirestoreSchema.Limits.maxDisplayName)),
            FirestoreSchema.Fields.participantUids: participants,
            FirestoreSchema.Fields.callType: callType.rawValue,
            FirestoreSchema.Fields.status: CallStatus.ringing.rawValue,
            FirestoreSchema.Fields.createdAt: FieldValue.serverTimestamp(),
            FirestoreSchema.Fields.updatedAt: FieldValue.serverTimestamp()
        ])
        appendHistory(
            RecentCallEntry(
                id: ref.documentID,
                peerUid: calleeUid,
                peerName: callee.displayName,
                callType: callType.rawValue,
                isOutgoing: true,
                finalStatus: CallStatus.ringing.rawValue,
                timestamp: Date()
            )
        )
        return ActiveCall(
            id: ref.documentID,
            callerId: callerUid,
            calleeId: calleeUid,
            callerName: caller.displayName,
            calleeName: callee.displayName,
            participantUids: participants,
            callType: callType.rawValue,
            status: CallStatus.ringing.rawValue
        )
    }

    func answerCall(callId: String) async throws {
        try await db.collection(FirestoreSchema.Collections.calls).document(callId).updateData([
            FirestoreSchema.Fields.status: CallStatus.active.rawValue,
            FirestoreSchema.Fields.updatedAt: FieldValue.serverTimestamp()
        ])
    }

    func endAndDeleteCall(callId: String, myUid: String) async {
        guard !myUid.isEmpty else { return }
        let ref = db.collection(FirestoreSchema.Collections.calls).document(callId)
        if let snap = try? await ref.getDocument(), snap.exists {
            let participants = snap.get(FirestoreSchema.Fields.participantUids) as? [String] ?? []
            guard participants.contains(myUid) else { return }
        }
        try? await ref.delete()
    }

    func loadHistory() -> [RecentCallEntry] {
        guard let data = UserDefaults.standard.data(forKey: historyKey),
              let list = try? JSONDecoder().decode([RecentCallEntry].self, from: data) else {
            return []
        }
        return list.sorted { $0.timestamp > $1.timestamp }
    }

    func appendHistory(_ entry: RecentCallEntry) {
        var list = loadHistory().filter { $0.id != entry.id }
        list.insert(entry, at: 0)
        if list.count > 40 { list = Array(list.prefix(40)) }
        if let data = try? JSONEncoder().encode(list) {
            UserDefaults.standard.set(data, forKey: historyKey)
        }
    }
}
