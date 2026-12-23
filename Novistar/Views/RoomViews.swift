import SwiftUI
import UIKit

/// Экран комнаты во вкладке Discovery: сбор людей → выбор фильмов → свайпы → итоги.
struct RoomView: View {
    let center: RoomCenter
    let room: RoomState
    @State private var confirmExit = false

    var body: some View {
        VStack(spacing: 0) {
            header
            switch room.status {
            case .lobby: RoomLobby(center: center, room: room)
            case .picking: RoomPicking(center: center, room: room)
            case .voting:
                if room.deck.isEmpty {
                    RoomStandings(center: center, room: room)
                } else {
                    RoomVoting(center: center, room: room)
                }
            case .finished: RoomStandings(center: center, room: room)
            }
        }
        .background(Color(.systemBackground).ignoresSafeArea())
        .confirmationDialog("Leave the room?", isPresented: $confirmExit, titleVisibility: .visible) {
            Button("Leave", role: .destructive) { Task { await center.leave() } }
            if room.isHost {
                Button("Close room for everyone", role: .destructive) { Task { await center.close() } }
            }
            Button("Stay", role: .cancel) {}
        }
    }

    private var header: some View {
        HStack {
            Button { confirmExit = true } label: { RoomTopIcon(name: "xmark") }
                .accessibilityLabel("Leave room")
            Spacer()
            VStack(spacing: 0) {
                Text("Room").font(.headline)
                Text(room.code).font(.subheadline.monospacedDigit().weight(.semibold)).foregroundStyle(.secondary)
                    .accessibilityLabel("Room code \(room.code)")
            }
            Spacer()
            ShareLink(item: TitleLink.shareText(roomCode: room.code)) { RoomTopIcon(name: "square.and.arrow.up") }
                .accessibilityLabel("Share invite link")
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
    }
}

private struct RoomTopIcon: View {
    let name: String
    var body: some View {
        Image(systemName: name).font(.title3.weight(.semibold)).foregroundStyle(Color.primary)
            .frame(width: 44, height: 44).glassCircle()
    }
}

struct RoomAvatar: View {
    let center: RoomCenter
    let name: String
    let path: String?
    var size: CGFloat = 44

    var body: some View {
        RemoteImage(url: center.avatarURL(path)) { AvatarView(name: name, size: size) }
            .frame(width: size, height: size)
            .clipShape(Circle())
            .accessibilityLabel(name)
    }
}

/// Участники в ряд; `note` — подпись под именем (готов, осталось N).
private struct RoomMembersRow: View {
    let center: RoomCenter
    let room: RoomState
    let note: (RoomMember) -> (text: String, done: Bool)?

    var body: some View {
        ScrollView(.horizontal) {
            HStack(alignment: .top, spacing: 14) {
                ForEach(room.present) { member in
                    VStack(spacing: 4) {
                        RoomAvatar(center: center, name: member.name, path: member.avatarPath, size: 56)
                            .overlay(alignment: .bottomTrailing) {
                                if member.id == room.hostID {
                                    Image(systemName: "crown.fill").font(.system(size: 10))
                                        .foregroundStyle(.yellow)
                                        .padding(4).background(.black, in: Circle())
                                }
                            }
                        Text(member.id == room.me ? String(localized: "You") : member.name)
                            .font(.caption).lineLimit(1)
                        if let note = note(member) {
                            Text(note.text).font(.caption2)
                                .foregroundStyle(note.done ? Color.green : .secondary)
                        }
                    }
                    .frame(width: 68)
                }
            }
            .padding(.horizontal, 16)
        }
        .scrollIndicators(.hidden)
    }
}

/// Кнопка внизу этапа.
private struct RoomBottomButton: View {
    let title: LocalizedStringKey
    var dimmed = false
    var disabled = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title).font(.headline).frame(maxWidth: .infinity)
        }
        .buttonStyle(PrimaryButtonStyle(dimmed: dimmed))
        .controlSize(.large)
        .disabled(disabled)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }
}

// MARK: - Сбор людей

private struct RoomLobby: View {
    let center: RoomCenter
    let room: RoomState

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(spacing: 10) {
                        Text("Room code").font(.footnote).foregroundStyle(.secondary)
                        Text(room.code)
                            .font(.system(size: 46, weight: .bold, design: .rounded)).monospacedDigit().kerning(6)
                            .textSelection(.enabled)
                        ShareLink(item: TitleLink.shareText(roomCode: room.code)) {
                            Label("Share invite link", systemImage: "link").font(.headline)
                        }
                        .buttonStyle(.primary)
                    }
                    .frame(maxWidth: .infinity)

                    Text("In the room · \(room.present.count) of \(RoomRules.maxMembers)")
                        .font(.headline).padding(.horizontal, 16)
                    RoomMembersRow(center: center, room: room) { _ in nil }

                    Text("Invite friends").font(.headline).padding(.horizontal, 16)
                    if center.friends.isEmpty {
                        Text("Friends are people you follow who follow you back. Send them the link or the code.")
                            .font(.footnote).foregroundStyle(.secondary).padding(.horizontal, 16)
                    }
                    ForEach(center.friends) { friend in
                        HStack(spacing: 12) {
                            RoomAvatar(center: center, name: friend.name, path: friend.avatarPath)
                            VStack(alignment: .leading, spacing: 0) {
                                Text(friend.name).font(.subheadline.weight(.semibold))
                                Text("@\(friend.username)").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if friend.inRoom {
                                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                                    .accessibilityLabel("In the room")
                            } else {
                                Button(friend.invited ? "Invited" : "Invite") {
                                    Task { await center.invite(friend) }
                                }
                                .buttonStyle(.bordered)
                                .disabled(friend.invited)
                            }
                        }
                        .padding(.horizontal, 16)
                    }
                }
                .padding(.vertical, 12)
            }
            if room.isHost {
                RoomBottomButton(title: "Start", disabled: room.present.count < 2 || center.isBusy) {
                    Task { await center.advance() }
                }
            } else {
                Label("Waiting for the host to start…", systemImage: "hourglass")
                    .font(.subheadline).foregroundStyle(.secondary).padding(.vertical, 18)
            }
        }
        .task(id: room.present.count) { await center.refreshFriends() }
    }
}

// MARK: - Выбор фильмов

private struct RoomPicking: View {
    let center: RoomCenter
    let room: RoomState
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppSession.self) private var session
    @Environment(\.catalog) private var catalog

    @State private var query = ""
    @State private var found: [Movie] = []
    @State private var collectionIDs: Set<UUID> = []
    @State private var extra: [Movie] = []
    @State private var editing = false

    private var ready: Bool { room.myMember?.ready == true }

    private var collections: [MovieCollection] {
        guard let me = session.currentUser else { return [] }
        let repository = dependencies.collections
        let lists = [repository.existingWatchLater(of: me)].compactMap { $0 } + repository.collections(ownedBy: me)
        var seen: Set<UUID> = []
        return lists.filter { !$0.isWatched && !$0.items.isEmpty && seen.insert($0.id).inserted }
    }

    /// Всё отмеченное без повторов: сначала найденное поиском, затем из подборок.
    private var picks: [Movie] {
        var seen: Set<Int> = []
        let fromCollections = collections.filter { collectionIDs.contains($0.id) }.flatMap { collection in
            collection.items.sorted { $0.position < $1.position }.map(Movie.init(item:))
        }
        return (extra + fromCollections).filter { seen.insert($0.id).inserted }
    }

    var body: some View {
        if ready && !editing {
            waiting
        } else {
            chooser
        }
    }

    private var waiting: some View {
        VStack(spacing: 20) {
            Spacer()
            Image(systemName: "popcorn.fill").font(.system(size: 52)).foregroundStyle(.secondary)
            Text(room.myPicks.isEmpty ? "You’re just voting" : "You added \(room.myPicks.count)")
                .font(.title3.bold())
            Text(
                room.present.allSatisfy(\.ready) && room.poolCount == 0
                    ? "Nobody added a movie yet. Someone has to add at least one."
                    : "Voting starts when everyone is ready."
            )
            .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center).padding(.horizontal, 32)
            RoomMembersRow(center: center, room: room) { member in
                member.ready ? (String(localized: "Ready"), true) : (String(localized: "Choosing"), false)
            }
            Spacer()
            RoomBottomButton(title: "Change my movies", dimmed: true) { editing = true }
            if room.isHost {
                RoomBottomButton(title: "Start voting now", disabled: room.poolCount == 0 || center.isBusy) {
                    Task { await center.advance() }
                }
            }
        }
    }

    private var chooser: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Add a movie or series", text: $query).autocorrectionDisabled()
                if !query.isEmpty {
                    Button { query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                        .accessibilityLabel("Clear")
                }
            }
            .padding(.horizontal, 14).frame(height: 44)
            .glassCapsule()
            .padding(.horizontal, 16).padding(.bottom, 8)

            List {
                if query.isEmpty {
                    if !extra.isEmpty {
                        Section("Added by search") { ForEach(extra) { movieRow($0) } }
                    }
                    Section("Your collections") {
                        if collections.isEmpty {
                            Text("No collections yet. Add movies with the search above, or skip.")
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                        ForEach(collections) { collectionRow($0) }
                    }
                } else {
                    ForEach(found) { movieRow($0) }
                }
            }
            .listStyle(.plain)
            .scrollDismissesKeyboard(.immediately)

            if picks.count > RoomRules.maxPicks {
                Text("Up to \(RoomRules.maxPicks) per person: only the first \(RoomRules.maxPicks) will be added.")
                    .font(.caption).foregroundStyle(.orange).padding(.top, 6)
            }
            RoomBottomButton(
                title: picks.isEmpty ? "Skip — I’ll just vote" : "Add \(min(picks.count, RoomRules.maxPicks))",
                dimmed: picks.isEmpty, disabled: center.isBusy
            ) {
                let chosen = Array(picks.prefix(RoomRules.maxPicks))
                Task {
                    await center.submit(picks: chosen)
                    editing = false
                }
            }
        }
        .onAppear {
            // «Изменить»: прежний выбор остаётся отмеченным.
            if extra.isEmpty && collectionIDs.isEmpty { extra = room.myPicks.map(\.movie) }
        }
        .task(id: query) { await search() }
    }

    private func search() async {
        let text = query.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else {
            found = []
            return
        }
        try? await Task.sleep(for: .milliseconds(300))
        guard !Task.isCancelled else { return }
        async let movies = try? catalog.search(query: text, page: 1)
        async let series = try? catalog.searchSeries(query: text, page: 1)
        let all = await (movies?.results ?? []) + (series?.results ?? [])
        guard !Task.isCancelled else { return }
        found = all.sorted { ($0.popularity ?? 0) > ($1.popularity ?? 0) }
    }

    private func movieRow(_ movie: Movie) -> some View {
        let added = extra.contains { $0.id == movie.id }
        return Button {
            if added { extra.removeAll { $0.id == movie.id } } else { extra.append(movie) }
        } label: {
            HStack(spacing: 12) {
                PosterImage(path: movie.posterPath, title: movie.title, size: .w185).frame(width: 40)
                VStack(alignment: .leading) {
                    Text(movie.title).font(.subheadline.weight(.semibold)).lineLimit(2)
                    Text(movie.year ?? "").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: added ? "checkmark.circle.fill" : "plus.circle").font(.title2)
                    .foregroundStyle(added ? Color.green : .primary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func collectionRow(_ collection: MovieCollection) -> some View {
        let chosen = collectionIDs.contains(collection.id)
        return Button {
            if chosen { collectionIDs.remove(collection.id) } else { collectionIDs.insert(collection.id) }
        } label: {
            HStack(spacing: 12) {
                PosterImage(
                    path: collection.coverPosterPath ?? collection.items.min { $0.position < $1.position }?.posterPath,
                    title: collection.title, size: .w185
                )
                .frame(width: 40)
                VStack(alignment: .leading) {
                    Text(collection.title).font(.subheadline.weight(.semibold))
                    Text(filmsText(collection.items.count)).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: chosen ? "checkmark.circle.fill" : "circle").font(.title2)
                    .foregroundStyle(chosen ? Color.green : .secondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }
}

// MARK: - Свайпы

private struct RoomVoting: View {
    let center: RoomCenter
    let room: RoomState
    @State private var drag: CGSize = .zero
    @State private var opened: Movie?
    private let threshold: CGFloat = 100

    var body: some View {
        VStack(spacing: 14) {
            Text("\(room.deckTotal - room.deck.count + 1) of \(room.deckTotal)")
                .font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)

            ZStack {
                ForEach(Array(room.deck.prefix(2).enumerated()).reversed(), id: \.element.id) { index, movie in
                    card(movie, front: index == 0)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.horizontal, 28)

            if let movie = room.deck.first {
                VStack(spacing: 2) {
                    Text(movie.title).font(.title3.bold()).lineLimit(1)
                    Text(movie.year ?? " ").font(.footnote).foregroundStyle(.secondary)
                }
                .padding(.horizontal, 16)

                HStack(spacing: 36) {
                    round("xmark", tint: .red, label: "No") { swipe(movie, liked: false) }
                    round("info", tint: .primary, label: "Details") { opened = movie.movie }
                    round("heart.fill", tint: .green, label: "Yes") { swipe(movie, liked: true) }
                }
                .padding(.bottom, 12)
            }
        }
        .navigationDestination(item: $opened) { MovieDetailView(movie: $0) }
    }

    private func card(_ movie: RoomMovie, front: Bool) -> some View {
        let progress = front ? max(-1, min(1, drag.width / threshold)) : 0
        return PosterImage(path: movie.posterPath, title: movie.title, size: .w780)
            .overlay {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(progress > 0 ? Color.green : .red)
                    .opacity(0.35 * abs(progress))
            }
            .shadow(color: .black.opacity(0.3), radius: 14, y: 8)
            .offset(x: front ? drag.width : 0, y: front ? drag.height * 0.2 : 0)
            .rotationEffect(.degrees(front ? Double(drag.width / 25) : 0))
            .scaleEffect(front ? 1 : 0.94)
            .gesture(
                DragGesture()
                    .onChanged { drag = $0.translation }
                    .onEnded { value in
                        if value.predictedEndTranslation.width > 220 || value.translation.width > threshold {
                            swipe(movie, liked: true)
                        } else if value.predictedEndTranslation.width < -220 || value.translation.width < -threshold {
                            swipe(movie, liked: false)
                        } else {
                            withAnimation(.spring) { drag = .zero }
                        }
                    },
                including: front ? .all : .none
            )
            .onTapGesture { opened = movie.movie }
            .allowsHitTesting(front)
    }

    private func swipe(_ movie: RoomMovie, liked: Bool) {
        UIImpactFeedbackGenerator(style: liked ? .medium : .light).impactOccurred()
        withAnimation(.easeIn(duration: 0.18)) { drag = CGSize(width: liked ? 500 : -500, height: 0) }
        Task {
            try? await Task.sleep(for: .milliseconds(180))
            drag = .zero
            center.vote(movie, liked: liked)
        }
    }

    private func round(_ icon: String, tint: Color, label: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.title2.weight(.bold)).foregroundStyle(tint)
                .frame(width: 62, height: 62).glassCircle()
        }
        .disabled(drag.width != 0)
        .accessibilityLabel(label)
    }
}

// MARK: - Таблица голосов и итоги

private struct RoomStandings: View {
    let center: RoomCenter
    let room: RoomState

    private var finished: Bool { room.status == .finished }
    /// В итогах считаются все, кто голосовал, даже если уже вышел.
    private var voters: Int { room.members.count }
    private var unanimous: [RoomMovie] { room.results.filter { $0.supporters?.count == voters } }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                LazyVStack(spacing: 12) {
                    VStack(spacing: 4) {
                        Text(finished ? "Tonight’s pick" : "Live results").font(.title2.bold())
                        Text(subtitle).font(.subheadline).foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .padding(.horizontal, 16)

                    if !finished {
                        RoomMembersRow(center: center, room: room) { member in
                            member.remaining == 0
                                ? (String(localized: "Done"), true)
                                : (String(localized: "\(member.remaining) left"), false)
                        }
                    } else if let winner = room.results.first {
                        NavigationLink(value: winner.movie) {
                            VStack(spacing: 10) {
                                PosterImage(path: winner.posterPath, title: winner.title, size: .w500)
                                    .frame(width: 190)
                                    .shadow(color: Color.brand.opacity(0.55), radius: 24)
                                Text(winner.title).font(.title3.bold()).multilineTextAlignment(.center)
                                supporters(winner, size: 30)
                            }
                        }
                        .buttonStyle(.plain)
                        .padding(.vertical, 8)
                    }

                    ForEach(Array(room.results.enumerated()), id: \.element.id) { index, movie in
                        row(movie, place: index + 1)
                    }
                }
                .padding(.vertical, 12)
                .animation(.snappy, value: room.results)
            }
            if finished {
                RoomBottomButton(title: "Done", disabled: center.isBusy) { Task { await center.leave() } }
            } else if room.isHost {
                RoomBottomButton(title: "Finish now", dimmed: true, disabled: center.isBusy) {
                    Task { await center.advance() }
                }
            }
        }
    }

    private var subtitle: String {
        if !finished { return String(localized: "Waiting for everyone to finish swiping…") }
        if unanimous.count == 1 { return String(localized: "Everyone agreed!") }
        if unanimous.count > 1 { return String(localized: "Everyone agreed on \(unanimous.count) movies") }
        return String(localized: "The most votes")
    }

    private func row(_ movie: RoomMovie, place: Int) -> some View {
        NavigationLink(value: movie.movie) {
            HStack(spacing: 12) {
                Text("\(place)").font(.headline.monospacedDigit()).foregroundStyle(.secondary).frame(width: 26)
                PosterImage(path: movie.posterPath, title: movie.title, size: .w185).frame(width: 46)
                VStack(alignment: .leading, spacing: 4) {
                    Text(movie.title).font(.subheadline.weight(.semibold)).lineLimit(2)
                        .multilineTextAlignment(.leading)
                    supporters(movie, size: 22)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text("\(movie.supporters?.count ?? 0)/\(voters)").font(.headline.monospacedDigit())
                    if movie.supporters?.count == voters {
                        Text("Everyone").font(.caption2.bold()).foregroundStyle(.green)
                    }
                }
            }
            .padding(.horizontal, 16)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func supporters(_ movie: RoomMovie, size: CGFloat) -> some View {
        let ids = Set(movie.supporters ?? [])
        return HStack(spacing: -size * 0.25) {
            ForEach(room.members.filter { ids.contains($0.id) }) { member in
                RoomAvatar(center: center, name: member.name, path: member.avatarPath, size: size)
                    .overlay(Circle().stroke(Color(.systemBackground), lineWidth: 1.5))
            }
        }
    }
}
