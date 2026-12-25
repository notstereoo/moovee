import SwiftUI

/// Все уведомления. Нажатие открывает то, о чём уведомление.
struct NotificationsView: View {
    let center: CollaborationCenter
    /// Закрывает настройки: после входа в комнату нужно вернуться на вкладки.
    let close: () -> Void
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppSession.self) private var session
    @State private var unread: Set<UUID> = []
    @State private var openUser: LinkedUser?
    @State private var openCollection: LinkedCollection?

    var body: some View {
        Group {
            if center.notifications.isEmpty {
                ContentUnavailableView(
                    "No notifications yet", systemImage: "bell",
                    description: Text("Invitations, followers and likes will appear here."))
            } else {
                List(center.notifications) { note in
                    row(note).listRowBackground(unread.contains(note.id) ? Color.primary.opacity(0.08) : nil)
                }
                .refreshable { await center.refresh() }
            }
        }
        .navigationTitle("Notifications")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await center.refresh()
            unread = Set(center.notifications.filter { $0.readAt == nil }.map(\.id))
            await center.markAllRead()
        }
        .fullScreenCover(item: $openUser) { LinkedUserScreen(link: $0) }
        .fullScreenCover(item: $openCollection) { LinkedCollectionScreen(link: $0) }
    }

    private func row(_ note: InboxNotification) -> some View {
        HStack(alignment: .top, spacing: 12) {
            AvatarView(name: note.actorName, url: center.avatarURL(note.avatarPath), size: 40)
                .onTapGesture { openUser = LinkedUser(id: note.actorID) }
            VStack(alignment: .leading, spacing: 6) {
                Text(message(note))
                Text(note.createdAt, format: .relative(presentation: .named))
                    .font(.caption).foregroundStyle(.secondary)
                answer(note)
            }
            Spacer(minLength: 0)
        }
        .contentShape(.rect)
        .onTapGesture { open(note) }
    }

    @ViewBuilder
    private func answer(_ note: InboxNotification) -> some View {
        switch note.type {
        case "collab_invite":
            if note.pending {
                buttons {
                    guard let me = session.currentUser else { return }
                    Task { await center.respond(to: note, accept: true, me: me) }
                } decline: {
                    guard let me = session.currentUser else { return }
                    Task { await center.respond(to: note, accept: false, me: me) }
                }
            } else {
                status(
                    note.resolution == "accepted"
                        ? "Accepted" : note.resolution == "declined" ? "Declined" : "This invitation is no longer valid")
            }
        case "room_invite":
            if note.pending, let rooms = dependencies.rooms, let invite = roomInvite(note) {
                buttons {
                    close()
                    Task { await rooms.accept(invite) }
                } decline: {
                    Task {
                        await rooms.decline(invite)
                        await center.refresh()
                    }
                }
            } else {
                status("This invitation is no longer valid")
            }
        default:
            EmptyView()
        }
    }

    private func buttons(accept: @escaping () -> Void, decline: @escaping () -> Void) -> some View {
        HStack(spacing: 10) {
            Button("Accept", action: accept)
                .buttonStyle(.borderedProminent)
                .foregroundStyle(Color(.systemBackground))
            Button("Decline", action: decline).buttonStyle(.bordered)
        }
    }

    private func status(_ text: LocalizedStringKey) -> some View {
        Text(text).font(.footnote).foregroundStyle(.secondary)
    }

    private func roomInvite(_ note: InboxNotification) -> RoomInvite? {
        note.roomID.map {
            RoomInvite(
                roomID: $0, inviterID: note.actorID, username: note.username, displayName: note.displayName,
                avatarPath: note.avatarPath)
        }
    }

    private func message(_ note: InboxNotification) -> String {
        let name = note.actorName
        let title = note.collectionTitle ?? ""
        return switch note.type {
        case "collab_invite": String(localized: "\(name) invites you to co-author “\(title)”")
        case "collab_accepted": String(localized: "\(name) is now a co-author of “\(title)”")
        case "collab_removed": String(localized: "\(name) removed you from the co-authors of “\(title)”")
        case "room_invite": String(localized: "\(name) invites you to a room")
        case "follow": String(localized: "\(name) started following you")
        case "collection_like": String(localized: "\(name) liked your collection “\(title)”")
        case "review_like": String(localized: "\(name) liked your review")
        case "review_comment": String(localized: "\(name) commented on your review")
        case "repost": String(localized: "\(name) reposted your review")
        default: name
        }
    }

    private func open(_ note: InboxNotification) {
        switch note.type {
        case "follow":
            openUser = LinkedUser(id: note.actorID)
        case "collection_like", "collab_accepted", "collab_removed":
            openCollection = note.collectionID.map { LinkedCollection(id: $0, ownerID: nil, editorialKey: "") }
        case "collab_invite" where note.resolution == "accepted":
            openCollection = note.collectionID.map { LinkedCollection(id: $0, ownerID: nil, editorialKey: "") }
        default:
            break
        }
    }
}
