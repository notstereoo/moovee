import SwiftUI

/// Авторы общей подборки: первые два и кнопка «ещё», открывающая весь список.
struct AuthorsRow: View {
    let authors: [UserAccount]
    @State private var showAll = false

    var body: some View {
        HStack(spacing: 8) {
            HStack(spacing: -10) {
                ForEach(authors.prefix(CollaborationRules.shownAuthors)) { AvatarView(user: $0, size: 30) }
            }
            Text(authors.prefix(CollaborationRules.shownAuthors).map(\.shownName).joined(separator: ", "))
                .font(.callout.weight(.semibold)).lineLimit(1)
            if authors.count > CollaborationRules.shownAuthors {
                Text("+\(authors.count - CollaborationRules.shownAuthors) more")
                    .font(.footnote.weight(.semibold))
                    .padding(.horizontal, 10).padding(.vertical, 4)
                    .overlay(Capsule().stroke(Color.primary.opacity(0.28)))
            }
            Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.secondary)
        }
        .contentShape(.rect)
        // Нажатие вместо Button: в строке списка кнопка забрала бы все нажатия шапки.
        .onTapGesture { showAll = true }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityHint("Shows all authors")
        .sheet(isPresented: $showAll) { AuthorsSheet(authors: authors) }
    }
}

private struct AuthorsSheet: View {
    let authors: [UserAccount]
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List(authors) { user in
                NavigationLink(value: user) {
                    HStack(spacing: 12) {
                        AvatarView(user: user, size: 40)
                        VStack(alignment: .leading) {
                            Text(user.shownName)
                            Text("@\(user.username)").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .navigationTitle("Authors")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .appDestinations()
        }
        .presentationDetents([.medium, .large])
    }
}

/// Приглашение друзей в соавторы и управление теми, кто уже приглашён.
struct InviteCoauthorsSheet: View {
    let collectionID: UUID
    let center: CollaborationCenter
    @Environment(AppSession.self) private var session
    @Environment(\.dismiss) private var dismiss
    @State private var removing: CollabCandidate?

    private var taken: Int { center.candidates.count { $0.state != .friend } }

    var body: some View {
        NavigationStack {
            Group {
                if center.isLoadingCandidates {
                    ProgressView()
                } else if center.candidates.isEmpty {
                    ContentUnavailableView(
                        "No friends yet", systemImage: "person.2",
                        description: Text("You can invite people you follow who follow you back."))
                } else {
                    List {
                        Section {
                            ForEach(center.candidates) { row($0) }
                        } footer: {
                            Text("Co-authors can change everything except visibility and deleting. Up to \(CollaborationRules.maxCoauthors) people.")
                        }
                    }
                }
            }
            .navigationTitle("Invite co-authors")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .task {
                guard let me = session.currentUser else { return }
                await center.loadCandidates(of: collectionID, me: me)
            }
            .confirmationDialog(
                "Remove this co-author?",
                isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
                titleVisibility: .visible, presenting: removing
            ) { candidate in
                Button("Remove \(candidate.name)", role: .destructive) {
                    guard let me = session.currentUser else { return }
                    Task { await center.remove(candidate, from: collectionID, me: me) }
                }
                Button("Cancel", role: .cancel) {}
            } message: { _ in
                Text("Movies they added will stay.")
            }
        }
        .overlay(alignment: .bottom) { ToastHost() }
    }

    private func row(_ candidate: CollabCandidate) -> some View {
        HStack(spacing: 12) {
            AvatarView(name: candidate.name, url: center.avatarURL(candidate.avatarPath), size: 40)
            VStack(alignment: .leading) {
                Text(candidate.name)
                Text("@\(candidate.username)").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            switch candidate.state {
            case .friend:
                Button("Invite") { Task { await center.invite(candidate, to: collectionID) } }
                    .buttonStyle(.borderedProminent)
                    .foregroundStyle(Color(.systemBackground))
                    .disabled(taken >= CollaborationRules.maxCoauthors)
            case .invited:
                Button("Cancel invite") { Task { await center.cancelInvite(candidate, of: collectionID) } }
                    .buttonStyle(.bordered)
            case .member:
                Button("Remove", role: .destructive) { removing = candidate }
                    .buttonStyle(.bordered)
            }
        }
    }
}
