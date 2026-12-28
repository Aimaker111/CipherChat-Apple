import SwiftUI

struct CommunitiesView: View {
    @EnvironmentObject private var appState: AppState
    @State private var showCreateCommunity = false
    @State private var showCreateGroup = false
    @State private var selectedGroup: GroupChat?

    var body: some View {
        let theme = appState.theme
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    HStack {
                        CipherHeading(eyebrow: "Shared spaces", title: "Communities", theme: theme)
                        Spacer()
                        Menu {
                            Button { showCreateCommunity = true } label: {
                                Label("New Community", systemImage: "person.3.fill")
                            }
                            Button { showCreateGroup = true } label: {
                                Label("New Group Chat", systemImage: "bubble.left.and.bubble.right.fill")
                            }
                        } label: {
                            CipherIcon(name: "plus", size: 20)
                                .font(.title2)
                                .foregroundColor(theme.primary)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)

                    if let err = appState.communitiesState.errorMessage ?? appState.groupsState.errorMessage {
                        Text(err)
                            .font(.caption)
                            .foregroundColor(.white)
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(RoundedRectangle(cornerRadius: 12).fill(Color.red.opacity(0.9)))
                            .padding(.horizontal, 16)
                    }

                    if !appState.directory.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("People you know")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(theme.onSurfaceVariant)
                                .padding(.horizontal, 16)
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 14) {
                                    ForEach(appState.directory.prefix(12), id: \.safeId) { user in
                                        VStack(spacing: 6) {
                                            AvatarView(name: user.displayName, photoUrl: user.photoUrl, size: 54, isOnline: user.isOnline)
                                            Text(user.displayName.split(separator: " ").first.map(String.init) ?? user.displayName)
                                                .font(.caption2)
                                                .foregroundColor(theme.onSurface)
                                                .lineLimit(1)
                                        }
                                        .frame(width: 60)
                                    }
                                }
                                .padding(.horizontal, 16)
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        Text("Your communities")
                            .font(.headline)
                            .foregroundColor(theme.onSurface)
                            .padding(.horizontal, 16)

                        if case .loading = appState.communitiesState {
                            ProgressView().padding(.horizontal, 16)
                        } else if appState.communities.isEmpty {
                            Text("Create a community to bundle related groups and an admin-only announcements channel.")
                                .font(.subheadline)
                                .foregroundColor(theme.onSurfaceVariant)
                                .padding(16)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .cipherCard(theme, radius: 16)
                                .padding(.horizontal, 16)
                        } else {
                            ForEach(appState.communities, id: \.resolvedId) { community in
                                if let communityId = community.resolvedId {
                                    VStack(alignment: .leading, spacing: 8) {
                                        HStack(spacing: 12) {
                                            AvatarView(name: community.name, photoUrl: community.photoUrl, size: 46, badgeIcon: "person.3.fill")
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(community.name)
                                                    .font(.headline)
                                                    .foregroundColor(theme.onSurface)
                                                Text("\(community.memberUids.count) members")
                                                    .font(.caption)
                                                    .foregroundColor(theme.onSurfaceVariant)
                                            }
                                            Spacer()
                                        }
                                        let linkedGroups = appState.groups.filter { $0.communityId == communityId }
                                        ForEach(linkedGroups, id: \.resolvedId) { group in
                                            Button {
                                                selectedGroup = group
                                            } label: {
                                                HStack(spacing: 10) {
                                                    Image(systemName: group.updatesChannel ? "megaphone.fill" : "person.2.fill")
                                                        .foregroundColor(theme.primary)
                                                        .frame(width: 28)
                                                    Text(group.name)
                                                        .font(.subheadline.weight(.medium))
                                                        .foregroundColor(theme.onSurface)
                                                    Spacer()
                                                    CipherIcon(name: "chevron-right", size: 14)
                                                        .font(.caption)
                                                        .foregroundColor(theme.onSurfaceVariant)
                                                }
                                                .padding(.vertical, 6)
                                            }
                                            .buttonStyle(CipherPressStyle())
                                        }
                                    }
                                    .padding(14)
                                    .cipherCard(theme, radius: 18)
                                    .overlay(RoundedRectangle(cornerRadius: 18).stroke(theme.divider, lineWidth: 1))
                                    .padding(.horizontal, 16)
                                }
                            }
                        }
                    }

                    let standaloneGroups = appState.groups.filter { ($0.communityId ?? "").isEmpty }
                    if !standaloneGroups.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Group chats")
                                .font(.headline)
                                .foregroundColor(theme.onSurface)
                                .padding(.horizontal, 16)

                            ForEach(standaloneGroups, id: \.resolvedId) { group in
                                Button {
                                    selectedGroup = group
                                } label: {
                                    HStack(spacing: 12) {
                                        AvatarView(name: group.name, photoUrl: group.photoUrl, size: 46)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(group.name)
                                                .font(.headline)
                                                .foregroundColor(theme.onSurface)
                                            Text("\(group.memberUids.count) members")
                                                .font(.caption)
                                                .foregroundColor(theme.onSurfaceVariant)
                                        }
                                        Spacer()
                                        CipherIcon(name: "chevron-right", size: 14)
                                            .foregroundColor(theme.onSurfaceVariant)
                                    }
                                    .padding(12)
                                    .cipherCard(theme, radius: 16)
                                    .overlay(RoundedRectangle(cornerRadius: 16).stroke(theme.divider, lineWidth: 1))
                                    .padding(.horizontal, 16)
                                }
                                .buttonStyle(CipherPressStyle())
                            }
                        }
                    }
                }
                .padding(.bottom, 20)
            }
            .background(theme.backgroundGradient.ignoresSafeArea())
            .navigationDestination(
                isPresented: Binding(
                    get: { selectedGroup != nil },
                    set: { if !$0 { selectedGroup = nil } }
                )
            ) {
                if let group = selectedGroup {
                    GroupChatView(group: group)
                }
            }
            .sheet(isPresented: $showCreateCommunity) {
                CreateGroupOrCommunitySheet(isCommunity: true)
            }
            .sheet(isPresented: $showCreateGroup) {
                CreateGroupOrCommunitySheet(isCommunity: false)
            }
        }
    }
}

struct CreateGroupOrCommunitySheet: View {
    let isCommunity: Bool
    @EnvironmentObject private var appState: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var description = ""
    @State private var selectedUids: Set<String> = []
    @State private var isSaving = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                if let errorMessage {
                    Section {
                        Text(errorMessage)
                            .font(.footnote)
                            .foregroundColor(.red)
                    }
                }
                Section(isCommunity ? "Community Info" : "Group Info") {
                    TextField(isCommunity ? "Community name" : "Group name", text: $name)
                    TextField("Description (optional)", text: $description)
                }
                Section("Add Members") {
                    ForEach(appState.directory, id: \.safeId) { user in
                        if let uid = user.resolvedId {
                            Toggle(isOn: Binding(
                                get: { selectedUids.contains(uid) },
                                set: { on in
                                    if on { selectedUids.insert(uid) } else { selectedUids.remove(uid) }
                                }
                            )) {
                                Text(user.displayName)
                            }
                        }
                    }
                }
            }
            .platformGroupedForm()
            .navigationTitle(isCommunity ? "New Community" : "New Group")
            .inlineNavTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .disabled(isSaving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isSaving ? "Creating…" : "Create") {
                        Task { await create() }
                    }
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isSaving)
                }
            }
        }
        .desktopSheetFrame(minWidth: 480, minHeight: 460)
    }

    private func create() async {
        errorMessage = nil
        isSaving = true
        do {
            if isCommunity {
                try await appState.groupRepo.createCommunity(
                    name: name,
                    description: description,
                    creatorUid: appState.myUid,
                    memberUids: Array(selectedUids)
                )
            } else {
                try await appState.groupRepo.createGroup(
                    name: name,
                    description: description,
                    creatorUid: appState.myUid,
                    memberUids: Array(selectedUids)
                )
            }
            isSaving = false
            dismiss()
        } catch {
            // Keep sheet open on failure so the user sees the error and keeps their input.
            errorMessage = FirestoreSchema.userReadableError(error)
            isSaving = false
        }
    }
}
