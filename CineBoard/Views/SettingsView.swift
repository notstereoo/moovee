import SwiftUI

/// Базовые настройки: профиль, приватность, автовоспроизведение трейлеров, очистка кэша, о приложении, выход и удаление.
struct SettingsView: View {
    @Environment(AppSession.self) private var session
    @Environment(\.dismiss) private var dismiss
    @AppStorage(SettingsKeys.autoplayTrailers) private var autoplayTrailers = true
    @State private var showEditProfile = false
    @State private var showDelete = false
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

    var body: some View {
        NavigationStack {
            List {
                Section("Account") {
                    Button("Edit profile", systemImage: "pencil") { showEditProfile = true }
                    Toggle("Private profile", isOn: isPrivate)
                }

                Section {
                    Toggle("Autoplay trailers", isOn: $autoplayTrailers)
                } header: {
                    Text("Playback")
                } footer: {
                    Text("When off, movie pages show a still picture and the trailer plays only when you tap it.")
                }

                Section {
                    Button("Clear image cache", systemImage: "trash") { confirmClear = true }
                } header: {
                    Text("Storage")
                } footer: {
                    Text("Removes downloaded pictures and saved catalog pages. Your collections and reviews are not affected.")
                }

                Section("About") {
                    LabeledContent("Version", value: version)
                    if let url = URL(string: "https://www.themoviedb.org") {
                        Link(destination: url) { Label("Movie data by TMDB", systemImage: "link") }
                    }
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
    static let autoplayTrailers = "autoplayTrailers"
}

@MainActor
enum CacheCleaner {
    static func clearAll() {
        ImageCache.shared.removeAll()
        URLCache.shared.removeAllCachedResponses()
        DiskCatalogCache.standard.clear()
    }
}
