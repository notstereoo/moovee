import SwiftUI

// MARK: - Жалоба

private struct ReportSheet: View {
    let target: ReportTarget
    @Environment(AppDependencies.self) private var dependencies
    @Environment(\.dismiss) private var dismiss
    @State private var reason: ReportReason?
    @State private var details = ""
    @State private var isSending = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("Why are you reporting this?") {
                    ForEach(ReportReason.allCases) { item in
                        Button {
                            reason = item
                        } label: {
                            HStack {
                                Text(item.title).foregroundStyle(Color.primary)
                                Spacer()
                                if reason == item { Image(systemName: "checkmark").fontWeight(.semibold) }
                            }
                        }
                        .accessibilityAddTraits(reason == item ? .isSelected : [])
                    }
                }
                Section {
                    TextField("Details (optional)", text: $details, axis: .vertical)
                        .lineLimit(3...6)
                        .onChange(of: details) { _, new in
                            if new.count > ReportRules.maxDetails { details = String(new.prefix(ReportRules.maxDetails)) }
                        }
                } footer: {
                    Text("The person won't know who reported them.")
                }
            }
            .navigationTitle("Report")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Send") { send() }.disabled(reason == nil || isSending)
                }
            }
            .errorAlert($errorMessage)
        }
    }

    private func send() {
        guard let reason else { return }
        isSending = true
        Task {
            defer { isSending = false }
            do {
                try await dependencies.moderation.report(target, reason: reason, details: details)
                ToastCenter.shared.show(String(localized: "Report sent. Thank you."))
                dismiss()
            } catch {
                errorMessage = userMessage(for: error)
            }
        }
    }
}

extension View {
    /// Лист жалобы: открывается, когда задана цель.
    func reportSheet(_ target: Binding<ReportTarget?>) -> some View {
        sheet(item: target) { ReportSheet(target: $0) }
    }
}

// MARK: - Заблокированные

struct BlockedUsersView: View {
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppSession.self) private var session
    @State private var errorMessage: String?

    var body: some View {
        let list = dependencies.moderation.blocked
        Group {
            if list.isEmpty {
                ContentUnavailableView(
                    "No blocked users", systemImage: "hand.raised",
                    description: Text("You can block someone from the menu on their profile."))
            } else {
                List(list) { user in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(user.name)
                            Text(verbatim: "@\(user.username)").font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Unblock") {
                            Task {
                                do { try await dependencies.moderation.unblock(user.id) } catch {
                                    errorMessage = userMessage(for: error)
                                }
                            }
                        }
                        .buttonStyle(.bordered)
                    }
                }
            }
        }
        .navigationTitle("Blocked users")
        .navigationBarTitleDisplayMode(.inline)
        .task { await dependencies.moderation.activate(userID: session.currentUser?.id) }
        .errorAlert($errorMessage)
    }
}
