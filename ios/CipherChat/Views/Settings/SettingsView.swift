import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var appState: AppState
    @State private var showThemePicker = false
    @State private var showProfileEditor = false
    @State private var showAdminConsole = false

    var body: some View {
        let theme = appState.theme
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    CipherHeading(eyebrow: "Your account", title: "Settings",
                                  subtitle: "Profile, appearance and account preferences", theme: theme)
                        .padding(.horizontal, 18)
                        .padding(.top, 12)

                    Button { showProfileEditor = true } label: {
                        HStack(spacing: 14) {
                            AvatarView(
                                name: appState.currentProfile?.displayName ?? "You",
                                photoUrl: appState.currentProfile?.photoUrl,
                                size: 60,
                                isOnline: true
                            )
                            VStack(alignment: .leading, spacing: 4) {
                                Text(appState.currentProfile?.displayName ?? "CipherChat User")
                                    .font(.headline)
                                    .foregroundColor(theme.onSurface)
                                Text(appState.currentUser?.email ?? "")
                                    .font(.caption)
                                    .foregroundColor(theme.onSurfaceVariant)
                                if let bio = appState.currentProfile?.bio, !bio.isEmpty {
                                    Text(bio)
                                        .font(.caption)
                                        .foregroundColor(theme.onSurfaceVariant)
                                        .lineLimit(1)
                                }
                            }
                            Spacer()
                            CipherIcon(name: "chevron-right", size: 14)
                                .foregroundColor(theme.onSurfaceVariant)
                        }
                        .padding(16)
                        .cipherCard(theme, radius: 18)
                        .overlay(RoundedRectangle(cornerRadius: 18).stroke(theme.divider, lineWidth: 1))
                        .padding(.horizontal, 16)
                    }
                    .buttonStyle(CipherPressStyle())

                    settingsSection(title: "Appearance") {
                        settingsRow(icon: "paintpalette.fill", title: "Theme", subtitle: "\(theme.displayName) (\(theme.category))") {
                            showThemePicker = true
                        }
                    }

                    settingsSection(title: "Account") {
                        settingsRow(
                            icon: "shield.lefthalf.filled",
                            title: appState.isAdmin ? "Admin Console" : "Switch to Admin Account",
                            subtitle: appState.isAdmin ? "Verified owner • \(AppConfig.adminEmail)" : "Sign in as \(AppConfig.adminEmail) to moderate users"
                        ) {
                            if appState.isAdmin {
                                showAdminConsole = true
                            } else {
                                appState.switchToAdminAccount()
                            }
                        }

                        Divider().background(theme.divider)

                        settingsRow(icon: "rectangle.portrait.and.arrow.right", title: "Sign Out", subtitle: "Mark offline and sign out on this device", isDestructive: true) {
                            Task { await appState.signOut() }
                        }
                    }

                    Text("CipherChat \(AppPlatformInfo.platformName) v\(AppConfig.appVersion) (build \(AppConfig.buildNumber))")
                        .font(.caption)
                        .foregroundColor(theme.onSurfaceVariant)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 8)
                }
                .padding(.bottom, 24)
            }
            .background(theme.backgroundGradient.ignoresSafeArea())
            .sheet(isPresented: $showThemePicker) { ThemePickerSheet() }
            .sheet(isPresented: $showProfileEditor) { ProfileEditorView() }
            .navigationDestination(isPresented: $showAdminConsole) { AdminConsoleView() }
            .onAppear {
                if appState.openAdminAfterSignIn && appState.isAdmin {
                    appState.openAdminAfterSignIn = false
                    showAdminConsole = true
                }
            }
        }
    }

    private func settingsSection<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        let theme = appState.theme
        return VStack(alignment: .leading, spacing: 8) {
            Text(title.uppercased())
                .font(.caption.weight(.semibold))
                .foregroundColor(theme.onSurfaceVariant)
                .padding(.horizontal, 20)
            VStack(spacing: 0) {
                content()
            }
            .cipherCard(theme, radius: 18)
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(theme.divider, lineWidth: 1))
            .padding(.horizontal, 16)
        }
    }

    private func settingsRow(icon: String, title: String, subtitle: String, isDestructive: Bool = false, action: @escaping () -> Void) -> some View {
        let theme = appState.theme
        return Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: icon)
                    .font(.headline)
                    .foregroundColor(isDestructive ? .red : theme.primary)
                    .frame(width: 30)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.body.weight(.semibold))
                        .foregroundColor(isDestructive ? .red : theme.onSurface)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundColor(theme.onSurfaceVariant)
                }
                Spacer()
                CipherIcon(name: "chevron-right", size: 14)
                    .font(.caption)
                    .foregroundColor(theme.onSurfaceVariant)
            }
            .padding(14)
        }
        .buttonStyle(CipherPressStyle())
    }
}

private struct ThemePickerSheet: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let lightThemes = CipherThemes.all.filter { !$0.isDark }
        let darkThemes = CipherThemes.all.filter { $0.isDark }
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    themeGrid(title: "Light Themes (8)", items: lightThemes)
                    themeGrid(title: "Dark Themes (11)", items: darkThemes)
                }
                .padding(16)
            }
            .background(appState.theme.backgroundGradient.ignoresSafeArea())
            .navigationTitle("Themes")
            .inlineNavTitle()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .desktopSheetFrame(minWidth: 540, minHeight: 520)
    }

    private func themeGrid(title: String, items: [CipherThemeSpec]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.headline)
                .foregroundColor(appState.theme.onSurface)
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                ForEach(items) { spec in
                    let isSelected = spec.id == appState.selectedThemeId
                    Button {
                        appState.selectedThemeId = spec.id
                    } label: {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 6) {
                                Circle().fill(spec.accentGradient).frame(width: 24, height: 24)
                                RoundedRectangle(cornerRadius: 6).fill(spec.sentBubbleGradient).frame(height: 16)
                            }
                            Text(spec.displayName)
                                .font(.caption.weight(.semibold))
                                .foregroundColor(spec.onSurface)
                                .lineLimit(1)
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 14).fill(spec.cardSurface))
                        .overlay(
                            RoundedRectangle(cornerRadius: 14)
                                .stroke(isSelected ? spec.primary : spec.divider, lineWidth: isSelected ? 2.5 : 1)
                        )
                    }
                    .buttonStyle(CipherPressStyle())
                }
            }
        }
    }
}

private struct ProfileEditorView: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var bio = ""
    @State private var isSaving = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                if let errorMessage {
                    Section {
                        Text(errorMessage).font(.footnote).foregroundColor(.red)
                    }
                }
                Section("Profile") {
                    TextField("Display name", text: $name)
                    TextField("Bio", text: $bio)
                }
            }
            .platformGroupedForm()
            .navigationTitle("Edit Profile")
            .inlineNavTitle()
            .onAppear {
                name = appState.currentProfile?.displayName ?? ""
                bio = appState.currentProfile?.bio ?? ""
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }.disabled(isSaving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isSaving ? "Saving…" : "Save") {
                        Task {
                            errorMessage = nil
                            isSaving = true
                            do {
                                try await appState.authService.updateProfile(uid: appState.myUid, displayName: name, bio: bio)
                                appState.currentProfile?.displayName = name.trimmingCharacters(in: .whitespacesAndNewlines)
                                appState.currentProfile?.bio = bio.trimmingCharacters(in: .whitespacesAndNewlines)
                                isSaving = false
                                dismiss()
                            } catch {
                                errorMessage = FirestoreSchema.userReadableError(error)
                                isSaving = false
                            }
                        }
                    }
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isSaving)
                }
            }
        }
        .desktopSheetFrame(minWidth: 420, minHeight: 280)
    }
}
