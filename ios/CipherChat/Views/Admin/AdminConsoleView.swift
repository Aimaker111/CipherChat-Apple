import SwiftUI
import FirebaseFirestore

struct AdminConsoleView: View {
    @EnvironmentObject private var appState: AppState
    @State private var rowsState: LoadState<[AdminUserRow]> = .loading
    @State private var emailsByUid: [String: String] = [:]
    @State private var searchText = ""
    @State private var filter = 0 // 0=All, 1=Active, 2=Banned
    @State private var regs: [ListenerRegistration] = []
    @State private var banTarget: AdminUserRow?
    @State private var banReason = ""
    @State private var unbanTarget: AdminUserRow?
    @State private var deleteTarget: AdminUserRow?
    @State private var deleteAlsoBan = true
    @State private var deleteReason = ""
    @State private var isMutating = false
    @State private var statusBanner: (message: String, isError: Bool)?

    private var rows: [AdminUserRow] {
        rowsState.value ?? []
    }

    private var filteredRows: [AdminUserRow] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return rows.filter { row in
            if filter == 1 && row.isBanned { return false }
            if filter == 2 && !row.isBanned { return false }
            guard !q.isEmpty else { return true }
            let email = (emailsByUid[row.id] ?? "").lowercased()
            return row.profile.displayName.lowercased().contains(q) ||
                   row.id.lowercased().contains(q) ||
                   email.contains(q)
        }
    }

    var body: some View {
        let theme = appState.theme
        Group {
            if !appState.isAdmin {
                VStack(spacing: 12) {
                    Image(systemName: "lock.slash.fill").font(.largeTitle).foregroundColor(.red)
                    Text("Admin access restricted")
                        .font(.headline).foregroundColor(theme.onSurface)
                    Text("Sign in with verified \(AppConfig.adminEmail) to access moderation. Real authorization is enforced server-side in Firestore Rules.")
                        .font(.subheadline).foregroundColor(theme.onSurfaceVariant)
                        .multilineTextAlignment(.center)
                }
                .padding()
            } else {
                ScrollView {
                    VStack(spacing: 14) {
                        CipherHeading(eyebrow: "Administration", title: "Admin console",
                                      subtitle: "Review account activity and moderation", theme: theme)
                            .padding(.horizontal, 16)
                            .padding(.top, 12)
                        HStack(spacing: 10) {
                            statCard("Total", "\(rows.count)", theme.primary)
                            statCard("Active", "\(rows.filter { !$0.isBanned }.count)", .green)
                            statCard("Banned", "\(rows.filter { $0.isBanned }.count)", .red)
                        }
                        .padding(.horizontal, 16)

                        Picker("Filter", selection: $filter) {
                            Text("All").tag(0)
                            Text("Active").tag(1)
                            Text("Banned").tag(2)
                        }
                        .pickerStyle(.segmented)
                        .padding(.horizontal, 16)

                        if let statusBanner {
                            Text(statusBanner.message)
                                .font(.caption.weight(.medium))
                                .foregroundColor(.white)
                                .padding(10)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(RoundedRectangle(cornerRadius: 10).fill(statusBanner.isError ? Color.red.opacity(0.92) : Color.green.opacity(0.85)))
                                .padding(.horizontal, 16)
                        }

                        switch rowsState {
                        case .idle, .loading:
                            ProgressView("Loading users…").padding(.vertical, 32)
                        case .failed(let message):
                            VStack(spacing: 8) {
                                Image(systemName: "exclamationmark.triangle.fill").foregroundColor(.orange)
                                Text(message).font(.subheadline).multilineTextAlignment(.center)
                            }
                            .padding(.vertical, 32)
                        case .loaded:
                            LazyVStack(spacing: 10) {
                                ForEach(filteredRows) { row in
                                    userCard(row)
                                }
                            }
                            .padding(.horizontal, 16)
                        }

                        Text("Client deletion removes the Firestore profile and private email document only (historical chats, groups, and the Firebase Auth login itself are NOT removed unless deleted from a trusted backend or Firebase Console). Every moderation action is recorded in adminAuditLogs.")
                            .font(.caption2)
                            .foregroundColor(theme.onSurfaceVariant)
                            .multilineTextAlignment(.center)
                            .padding(16)
                    }
                    .padding(.vertical, 12)
                }
                .searchable(text: $searchText, prompt: "Search name, email, or UID")
            }
        }
        .background(theme.backgroundGradient.ignoresSafeArea())
        .navigationTitle("Admin Console")
        .inlineNavTitle()
        .onAppear {
            guard appState.isAdmin else { return }
            detach()
            rowsState = .loading
            regs = appState.adminRepo.listenAllUsersAndBans { state in
                rowsState = state
            }
        }
        .onDisappear { detach() }
        .alert("Ban User", isPresented: Binding(get: { banTarget != nil }, set: { if !$0 { banTarget = nil } })) {
            TextField("Reason (optional)", text: $banReason)
            Button("Ban", role: .destructive) {
                if let target = banTarget {
                    Task { await performBan(target) }
                }
            }
            .disabled(isMutating)
            Button("Cancel", role: .cancel) { banReason = ""; banTarget = nil }
        } message: {
            Text("Suspend \(banTarget?.profile.displayName ?? "this user") and hide them from the directory?")
        }
        .alert("Unban User", isPresented: Binding(get: { unbanTarget != nil }, set: { if !$0 { unbanTarget = nil } })) {
            Button("Unban") {
                if let target = unbanTarget {
                    Task { await performUnban(target) }
                }
            }
            .disabled(isMutating)
            Button("Cancel", role: .cancel) { unbanTarget = nil }
        } message: {
            Text("Restore CipherChat access for \(unbanTarget?.profile.displayName ?? "this user")?")
        }
        .sheet(item: $deleteTarget) { target in
            NavigationStack {
                Form {
                    Section {
                        Text("This deletes \(target.profile.displayName)'s Firestore profile and private email document only. Existing chat messages, group documents, and their Firebase Auth login are not deleted by this client action.")
                            .font(.subheadline)
                        Toggle("Also ban UID so they cannot come back", isOn: $deleteAlsoBan)
                        TextField("Reason (optional)", text: $deleteReason)
                    }
                }
                .platformGroupedForm()
                .navigationTitle("Delete User Profile")
                .inlineNavTitle()
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { deleteTarget = nil }.disabled(isMutating)
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button(isMutating ? "Deleting…" : "Delete", role: .destructive) {
                            Task { await performDelete(target) }
                        }
                        .disabled(isMutating)
                    }
                }
            }
            .desktopSheetFrame(minWidth: 440, minHeight: 300)
        }
    }

    private func detach() {
        regs.forEach { $0.remove() }
        regs.removeAll()
    }

    private func performBan(_ target: AdminUserRow) async {
        isMutating = true
        do {
            try await appState.adminRepo.banUser(target: target.profile, reason: banReason)
            statusBanner = ("Banned \(target.profile.displayName).", false)
        } catch {
            statusBanner = (FirestoreSchema.userReadableError(error), true)
        }
        banReason = ""
        banTarget = nil
        isMutating = false
    }

    private func performUnban(_ target: AdminUserRow) async {
        isMutating = true
        do {
            try await appState.adminRepo.unbanUser(targetUid: target.id)
            statusBanner = ("Unbanned \(target.profile.displayName).", false)
        } catch {
            statusBanner = (FirestoreSchema.userReadableError(error), true)
        }
        unbanTarget = nil
        isMutating = false
    }

    private func performDelete(_ target: AdminUserRow) async {
        isMutating = true
        do {
            try await appState.adminRepo.deleteUser(target: target.profile, alsoBan: deleteAlsoBan, reason: deleteReason)
            statusBanner = ("Deleted profile for \(target.profile.displayName).", false)
            deleteTarget = nil
        } catch {
            statusBanner = (FirestoreSchema.userReadableError(error), true)
        }
        deleteReason = ""
        deleteAlsoBan = true
        isMutating = false
    }

    private func statCard(_ title: String, _ value: String, _ accent: Color) -> some View {
        let theme = appState.theme
        return VStack(spacing: 4) {
            Text(value).font(.title2.weight(.bold)).foregroundColor(accent)
            Text(title).font(.caption).foregroundColor(theme.onSurfaceVariant)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .cipherCard(theme, radius: 14)
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(theme.divider, lineWidth: 1))
    }

    private func userCard(_ row: AdminUserRow) -> some View {
        let theme = appState.theme
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                AvatarView(name: row.profile.displayName, photoUrl: row.profile.photoUrl, size: 46, isOnline: row.profile.isOnline && !row.isBanned)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(row.profile.displayName)
                            .font(.headline)
                            .foregroundColor(theme.onSurface)
                        if row.isSelfAdmin {
                            badge("ADMIN", theme.primary)
                        } else if row.isBanned {
                            badge("BANNED", .red)
                        }
                    }
                    if let email = emailsByUid[row.id] ?? row.email {
                        Text(email)
                            .font(.caption)
                            .foregroundColor(theme.onSurfaceVariant)
                    } else {
                        Button("Load email") {
                            Task {
                                if let fetched = await appState.adminRepo.fetchUserEmail(uid: row.id) {
                                    emailsByUid[row.id] = fetched
                                } else {
                                    emailsByUid[row.id] = "Email unavailable"
                                }
                            }
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundColor(theme.primary)
                    }
                    Text("UID: \(row.id.prefix(16))…")
                        .font(.caption2)
                        .foregroundColor(theme.onSurfaceVariant)
                }
                Spacer()
            }

            if !row.isSelfAdmin {
                HStack(spacing: 10) {
                    if row.isBanned {
                        Button("Unban") { unbanTarget = row }
                            .buttonStyle(.borderedProminent)
                            .tint(.green)
                            .disabled(isMutating)
                    } else {
                        Button("Ban") {
                            banReason = ""
                            banTarget = row
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.orange)
                        .disabled(isMutating)
                    }

                    Button("Delete", role: .destructive) {
                        deleteAlsoBan = true
                        deleteReason = ""
                        deleteTarget = row
                    }
                    .buttonStyle(.bordered)
                    .disabled(isMutating)
                }
            }
        }
        .padding(14)
        .cipherCard(theme, radius: 16)
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(row.isBanned ? Color.red.opacity(0.6) : theme.divider, lineWidth: 1))
    }

    private func badge(_ text: String, _ color: Color) -> some View {
        Text(text)
            .font(.caption2.weight(.bold))
            .foregroundColor(.white)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Capsule().fill(color))
    }
}
