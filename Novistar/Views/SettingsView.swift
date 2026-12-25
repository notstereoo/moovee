import SwiftUI

/// Настройки: аккаунт, приватность и безопасность, уведомления, контент, хранилище, о приложении, выход и удаление.
struct SettingsView: View {
    @Environment(AppSession.self) private var session
    @Environment(\.dismiss) private var dismiss
    @State private var showEditProfile = false
    @State private var showDelete = false
    @State private var showTaste = false
    @Environment(AppDependencies.self) private var dependencies
    @State private var confirmLogout = false
    @State private var confirmClear = false
    @State private var errorMessage: String?

    private var isPrivate: Binding<Bool> {
        Binding(
            get: { session.currentUser?.isProfilePrivate ?? false },
            set: { newValue in
                do { try session.setProfilePrivate(newValue) } catch { errorMessage = userMessage(for: error) }
            })
    }

    private var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = info?["CFBundleVersion"] as? String ?? "1"
        return "\(short) (\(build))"
    }

    /// Выбирать язык есть из чего, только когда в приложении больше одного перевода.
    private static var hasLanguageChoice: Bool { Bundle.main.localizations.filter { $0 != "Base" }.count > 1 }

    private static var languageName: String {
        let code = Bundle.main.preferredLocalizations.first ?? "en"
        return Locale(identifier: code).localizedString(forLanguageCode: code)?.capitalized ?? code
    }

    var body: some View {
        NavigationStack {
            List {
                Section("Account") {
                    Button("Edit profile", systemImage: "pencil") { showEditProfile = true }
                }

                Section("Privacy and safety") {
                    Toggle(isOn: isPrivate) { Label("Private profile", systemImage: "lock") }.tint(.green)
                    NavigationLink {
                        BlockedUsersView()
                    } label: {
                        Label("Blocked users", systemImage: "hand.raised")
                    }
                }

                if let center = dependencies.collaboration {
                    Section {
                        NavigationLink {
                            NotificationsView(center: center) { dismiss() }
                        } label: {
                            Label("Notifications", systemImage: "bell")
                                .badge(center.unreadCount)
                        }
                    }
                }

                if dependencies.preferences.isAvailable || Self.hasLanguageChoice {
                    Section {
                        if dependencies.preferences.isAvailable {
                            Button("Favorite movies and actors", systemImage: "sparkles") { showTaste = true }
                            NavigationLink {
                                HiddenTitlesView()
                            } label: {
                                Label("Not interested", systemImage: "eye.slash")
                            }
                        }
                        if Self.hasLanguageChoice, let url = URL(string: UIApplication.openSettingsURLString) {
                            Link(destination: url) {
                                LabeledContent {
                                    Text(verbatim: Self.languageName)
                                } label: {
                                    Label("Language", systemImage: "globe")
                                }
                            }
                        }
                    } header: {
                        Text("Content")
                    } footer: {
                        if dependencies.preferences.isAvailable {
                            Text("Your picks adapt to what you save, rate and hide.")
                        }
                    }
                }

                Section {
                    Button("Clear image cache", systemImage: "trash") { confirmClear = true }
                } header: {
                    Text("Storage")
                } footer: {
                    Text("Removes downloaded pictures and saved catalog pages. Your collections and reviews are not affected.")
                }

                Section {
                    LabeledContent("Version", value: version)
                    if let url = URL(string: "https://www.themoviedb.org") {
                        Link(destination: url) { Label("Movie data by TMDB", systemImage: "link") }
                    }
                } header: {
                    Text("About")
                } footer: {
                    Text("Movie data provided by TMDB. This app uses the TMDB API but is not endorsed or certified by TMDB.\nStreaming data by JustWatch.")
                }

                Section {
                    Button("Log out", systemImage: "rectangle.portrait.and.arrow.right", role: .destructive) {
                        confirmLogout = true
                    }
                    Button("Delete account…", systemImage: "person.crop.circle.badge.minus", role: .destructive) {
                        showDelete = true
                    }
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .sheet(isPresented: $showEditProfile) { ProfileEditorView() }
            .sheet(isPresented: $showDelete) { DeleteAccountView() }
            .fullScreenCover(isPresented: $showTaste) { OnboardingView(editing: true) }
            .confirmationDialog("Log out of your account?", isPresented: $confirmLogout, titleVisibility: .visible) {
                Button("Log out", role: .destructive) {
                    dismiss()
                    session.logout()
                }
                Button("Cancel", role: .cancel) {}
            }
            .confirmationDialog("Clear cached pictures and catalog pages?", isPresented: $confirmClear, titleVisibility: .visible) {
                Button("Clear cache", role: .destructive) {
                    CacheCleaner.clearAll()
                    ToastCenter.shared.show(String(localized: "Cache cleared"))
                }
                Button("Cancel", role: .cancel) {}
            }
            .errorAlert($errorMessage)
        }
    }
}

enum SettingsKeys {
}

@MainActor
enum CacheCleaner {
    static func clearAll() {
        ImageCache.shared.removeAll()
        URLCache.shared.removeAllCachedResponses()
        DiskCatalogCache.standard.clear()
    }
}
