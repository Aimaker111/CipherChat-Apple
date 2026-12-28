import SwiftUI

struct MacCommunitiesSplitView: View {
    @EnvironmentObject private var appState: AppState
    @State private var selectedGroup: GroupChat?
    @State private var showCreateCommunity = false
    @State private var showCreateGroup = false

    var body: some View {
        let theme = appState.theme
        HSplitView {
            VStack(spacing: 0) {
                HStack {
                    Text("Communities & Groups")
                        .font(.headline)
                        .foregroundColor(theme.onSurface)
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
                            .foregroundColor(theme.primary)
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(theme.surface2)

                Divider()

                if let err = appState.communitiesState.errorMessage ?? appState.groupsState.errorMessage {
                    Text(err)
                        .font(.caption)
                        .foregroundColor(.white)
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.red.opacity(0.9))
                }

                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        if case .loading = appState.communitiesState {
                            ProgressView("Loading communities…")
                                .padding()
                        } else if !appState.communities.isEmpty {
                            ForEach(appState.communities, id: \.resolvedId) { community in
                                if let communityId = community.resolvedId {
                                    VStack(alignment: .leading, spacing: 6) {
                                        HStack(spacing: 8) {
                                            AvatarView(name: community.name, photoUrl: community.photoUrl, size: 32, badgeIcon: "person.3.fill")
                                            VStack(alignment: .leading, spacing: 1) {
                                                Text(community.name)
                                                    .font(.subheadline.weight(.semibold))
                                                    .foregroundColor(theme.onSurface)
                                                Text("\(community.memberUids.count) members")
                                                    .font(.caption2)
                                                    .foregroundColor(theme.onSurfaceVariant)
                                            }
                                        }
                                        .padding(.horizontal, 8)

                                        let linkedGroups = appState.groups.filter { $0.communityId == communityId }
                                        ForEach(linkedGroups, id: \.resolvedId) { group in
                                            groupRow(group)
                                        }
                                    }
                                    .padding(10)
                                    .background(RoundedRectangle(cornerRadius: 12).fill(theme.cardSurface))
                                }
                            }
                        }

                        let standaloneGroups = appState.groups.filter { ($0.communityId ?? "").isEmpty }
                        if !standaloneGroups.isEmpty {
                            Text("Groups")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(theme.onSurfaceVariant)
                                .padding(.horizontal, 4)

                            ForEach(standaloneGroups, id: \.resolvedId) { group in
                                groupRow(group)
                            }
                        }

                        if appState.communities.isEmpty && standaloneGroups.isEmpty {
                            VStack(spacing: 10) {
                                Text("No communities or groups yet.")
                                    .font(.subheadline)
                                    .foregroundColor(theme.onSurfaceVariant)
                                Button("Create Community") { showCreateCommunity = true }
                                    .buttonStyle(.borderedProminent)
                                    .tint(theme.primary)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 40)
                        }
                    }
                    .padding(12)
                }
            }
            .frame(minWidth: 260, idealWidth: 300, maxWidth: 380)
            .background(theme.surface)

            Group {
                if let group = selectedGroup {
                    GroupChatView(group: group)
                        .id(group.resolvedId ?? group.name)
                } else {
                    VStack(spacing: 12) {
                        Image(systemName: "person.3")
                            .font(.system(size: 46))
                            .foregroundColor(theme.primary.opacity(0.75))
                        Text("Select a group or announcement channel")
                            .font(.title3.weight(.semibold))
                            .foregroundColor(theme.onSurface)
                        Text("Messages use CCV2 group envelope encryption verified across every member key.")
                            .font(.subheadline)
                            .foregroundColor(theme.onSurfaceVariant)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: 360)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(theme.backgroundGradient)
                }
            }
            .frame(minWidth: 420)
        }
        .sheet(isPresented: $showCreateCommunity) {
            CreateGroupOrCommunitySheet(isCommunity: true)
        }
        .sheet(isPresented: $showCreateGroup) {
            CreateGroupOrCommunitySheet(isCommunity: false)
        }
    }

    private func groupRow(_ group: GroupChat) -> some View {
        let theme = appState.theme
        let isSelected = selectedGroup?.resolvedId == group.resolvedId && group.resolvedId != nil
        return Button {
            selectedGroup = group
        } label: {
            HStack(spacing: 10) {
                Image(systemName: group.updatesChannel ? "megaphone.fill" : "person.2.fill")
                    .foregroundColor(theme.primary)
                    .frame(width: 24)
                VStack(alignment: .leading, spacing: 2) {
                    Text(group.name)
                        .font(.subheadline.weight(.medium))
                        .foregroundColor(theme.onSurface)
                        .lineLimit(1)
                    Text("\(group.memberUids.count) members")
                        .font(.caption2)
                        .foregroundColor(theme.onSurfaceVariant)
                }
                Spacer()
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .fill(isSelected ? theme.activePill : Color.clear)
            )
        }
        .buttonStyle(CipherPressStyle())
    }
}
