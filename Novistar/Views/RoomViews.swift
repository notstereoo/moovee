import SwiftUI

/// Экран комнаты во вкладке Discovery: сбор людей и настройки → свайпы → итоги → новый раунд.
struct RoomView: View {
    let center: RoomCenter
    let room: RoomState

    var body: some View {
        content
            // Тот же переливающийся фон, что на старте Discovery; цвета — из жанров создателя.
            .background(GenreBackdrop(genres: backdropGenres))
    }

    private var backdropGenres: Set<Int> {
        guard room.mode != .collections else { return [] }
        return Set(room.settingsFilter?.genres ?? [])
    }

    /// Какой экран показан: по смене значения старый затухает, новый проявляется.
    private var stage: String {
        let done = room.myMember?.done == true
        return switch room.status {
        case .lobby: "lobby"
        case .picking: "picking"
        case .voting: done || room.deck.isEmpty ? "live" : "swipe"
        case .swiping: done ? "live" : "swipe"
        case .finished: "final"
        }
    }

    private var content: some View {
        ZStack {
            screen
                .id(stage)
                .transition(.asymmetric(insertion: .opacity.combined(with: .scale(scale: 0.98)), removal: .opacity))
        }
        .animation(.easeInOut(duration: 0.35), value: stage)
    }

    @ViewBuilder
    private var screen: some View {
        switch stage {
        case "lobby": RoomLobby(center: center, room: room)
        case "picking": RoomPicking(center: center, room: room)
        case "swipe": RoomSwipeScreen(center: center, room: room)
        default: RoomStandings(center: center, room: room)
        }
    }
}

/// Крестик, код комнаты и, в сборе людей у создателя, настройки.
private struct RoomHeader: View {
    let center: RoomCenter
    let room: RoomState
    var onSettings: (() -> Void)? = nil

    var body: some View {
        HStack {
            RoomExitButton(center: center, room: room)
            Spacer()
            VStack(spacing: 0) {
                Text("Room").font(.headline)
                Text(room.code).font(.subheadline.monospacedDigit().weight(.semibold)).foregroundStyle(.secondary)
                    .accessibilityLabel("Room code \(room.code)")
            }
            Spacer()
            if let onSettings {
                Button(action: onSettings) { RoomTopIcon(name: "gearshape") }
                    .accessibilityLabel("Room settings")
            } else {
                Color.clear.frame(width: 44, height: 44)
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
    }
}

/// Прокрутка на весь экран: шапка и кнопки лежат поверх без подложки, контент виден под ними,
/// а сверху он растворяется так же, как на других вкладках.
private struct RoomPage<Top: View, Content: View, Bottom: View>: View {
    @ViewBuilder let top: Top
    @ViewBuilder let content: Content
    @ViewBuilder let bottom: Bottom

    var body: some View {
        ScrollView { content.frame(maxWidth: .infinity) }
            .scrollDismissesKeyboard(.immediately)
            .softTopEdge(height: 150)
            .safeAreaInset(edge: .top, spacing: 0) { top }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                VStack(spacing: 10) { bottom }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 8)
                    .padding(.bottom, 20)
                    .modifier(Appear(index: 3))
            }
    }
}

/// Крестик комнаты: варианты выхода раскрываются прямо из кнопки.
struct RoomExitButton: View {
    let center: RoomCenter
    let room: RoomState

    var body: some View {
        Menu {
            Button("Leave room", systemImage: "rectangle.portrait.and.arrow.right") {
                Task { await center.leave() }
            }
            if room.isHost {
                Button("Close room for everyone", systemImage: "xmark.circle") {
                    Task { await center.close() }
                }
            }
        } label: {
            RoomTopIcon(name: "xmark")
        }
        .menuOrder(.fixed)
        .accessibilityLabel("Leave room")
    }
}

struct RoomTopIcon: View {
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

    @State private var width: CGFloat = 0

    var body: some View {
        // По центру, пока все помещаются; дальше — прокрутка. Ряд один и тот же, поэтому
        // при входе нового человека остальные плавно раздвигаются.
        ScrollView(.horizontal) {
            HStack(alignment: .top, spacing: 14) {
                ForEach(Array(room.present.enumerated()), id: \.element.id) { index, member in
                    face(member)
                        .modifier(Appear(index: index + 1))
                        .transition(.scale(scale: 0.4).combined(with: .opacity))
                }
            }
            .padding(.horizontal, 16)
            .frame(minWidth: width)
            .animation(.spring(response: 0.55, dampingFraction: 0.8), value: room.present.map(\.id))
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }

    private func face(_ member: RoomMember) -> some View {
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
                    .contentTransition(.numericText())
            }
        }
        .frame(width: 68)
    }
}

/// Кнопка внизу этапа: того же размера и на той же высоте, что «Surprise me» на стартовом экране.
private struct RoomBottomButton: View {
    let title: LocalizedStringKey
    var dimmed = false
    var disabled = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title).font(.headline).lineLimit(1).minimumScaleFactor(0.8).frame(width: 180)
        }
        .buttonStyle(PrimaryButtonStyle(dimmed: dimmed))
        .controlSize(.large)
        // Полупрозрачной кнопке нужна своя подложка: под ней прокручивается список.
        .background { if dimmed { Capsule().fill(.ultraThinMaterial) } }
        .disabled(disabled)
    }
}

// MARK: - Сбор людей

private struct RoomLobby: View {
    let center: RoomCenter
    let room: RoomState
    @Environment(\.catalog) private var catalog
    @State private var showSettings = false

    private var canInvite: Bool { room.isHost || room.guestsInvite != false }

    var body: some View {
        RoomPage {
            RoomHeader(center: center, room: room, onSettings: room.isHost ? { showSettings = true } : nil)
        } content: {
            VStack(alignment: .leading, spacing: 20) {
                VStack(spacing: 10) {
                    Text("Room code").font(.footnote).foregroundStyle(.secondary)
                    Text(room.code)
                        .font(.system(size: 46, weight: .bold, design: .rounded)).monospacedDigit().kerning(6)
                        .textSelection(.enabled)
                    if canInvite {
                        ShareLink(item: TitleLink.shareText(roomCode: room.code)) {
                            Label("Share invite link", systemImage: "link").font(.headline)
                        }
                        .buttonStyle(.primary)
                    }
                }
                .frame(maxWidth: .infinity)
                .modifier(Appear())

                VStack(spacing: 14) {
                    Text("In the room · \(room.present.count) of \(RoomRules.maxMembers)")
                        .font(.headline)
                        .contentTransition(.numericText())
                        .animation(.snappy, value: room.present.count)
                    RoomMembersRow(center: center, room: room) { _ in nil }
                }
                .frame(maxWidth: .infinity)

                RoomChoiceCard(room: room, onEdit: room.isHost ? { showSettings = true } : nil)
                    .modifier(Appear(index: 2))

                if canInvite {
                    invites
                }
            }
            .padding(.vertical, 12)
        } bottom: {
            if room.isHost {
                RoomBottomButton(title: "Start", disabled: room.present.count < 2 || center.isBusy) {
                    Task { await center.start(catalog: catalog) }
                }
            } else {
                Label("Waiting for the host to start…", systemImage: "hourglass")
                    .font(.subheadline).foregroundStyle(.secondary)
                    .padding(.horizontal, 16).padding(.vertical, 12)
                    .glassCapsule()
            }
        }
        .task(id: room.present.count) { await center.refreshFriends() }
        .sheet(isPresented: $showSettings) {
            RoomSettingsSheet(center: center, room: room)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
    }

    private var invites: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Invite friends").font(.headline).padding(.horizontal, 16)
            if center.friends.isEmpty {
                Text("Friends are people you follow who follow you back. Send them the link or the code.")
                    .font(.footnote).foregroundStyle(.secondary).padding(.horizontal, 16)
            }
            ForEach(Array(center.friends.enumerated()), id: \.element.id) { index, friend in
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
                            .transition(.scale.combined(with: .opacity))
                    } else {
                        Button(friend.invited ? "Invited" : "Invite") {
                            Task { await center.invite(friend) }
                        }
                        .buttonStyle(.bordered)
                        .disabled(friend.invited)
                    }
                }
                .padding(.horizontal, 16)
                .animation(.snappy, value: friend.inRoom)
                .modifier(Appear(index: index + 2))
            }
        }
        .modifier(Appear(index: 2))
    }
}

/// Что выбрал создатель: видно всем в комнате и обновляется вслед за настройками.
private struct RoomChoiceCard: View {
    let room: RoomState
    /// Только у создателя: нажатие открывает настройки.
    let onEdit: (() -> Void)?

    private struct Line: Identifiable, Equatable {
        let id: String
        let title: String
        let value: String
    }

    private var filter: DiscoverFilter { room.settingsFilter ?? DiscoverFilter() }
    private var discover: Bool { room.mode != .collections }

    private var genres: [GenreOption] {
        DiscoverOptions.genres(series: filter.series).filter { filter.genres.contains($0.id) }
    }

    /// Жанры и тип есть всегда, остальное — только если создатель это задал.
    private var lines: [Line] {
        var lines: [Line] = []
        func add(_ id: String, _ title: String, _ value: String) {
            lines.append(Line(id: id, title: title, value: value))
        }
        add("type", String(localized: "Type"), filter.series ? String(localized: "Series") : String(localized: "Movies"))
        if genres.isEmpty { add("genres", String(localized: "Genres"), String(localized: "Any")) }
        if filter.yearFrom != nil || filter.yearTo != nil {
            let years = DiscoverOptions.yearBounds
            add("years", String(localized: "Release years"),
                "\(filter.yearFrom ?? years.lowerBound) – \(filter.yearTo ?? years.upperBound)")
        }
        if filter.minRating > 0 {
            add("rating", String(localized: "Minimum rating"), "\(Int(filter.minRating.rounded()))+")
        }
        if let minutes = filter.maxRuntime {
            add("length", String(localized: "Length"),
                minutes == 90 ? String(localized: "Under 90 min")
                    : minutes == 120 ? String(localized: "Under 2 hours") : String(localized: "Under 3 hours"))
        }
        if let code = filter.language {
            add("language", String(localized: "Language"),
                DiscoverOptions.languages.first { $0.code == code }?.name ?? code)
        }
        if let age = AgeRating.label(filter.maxCertification) {
            add("age", String(localized: "Age rating"), String(localized: "Up to \(age)"))
        }
        if let actor = filter.withCastName { add("actor", String(localized: "Actor"), actor) }
        add("cards", String(localized: "Cards per person"), room.cardLimit.map(String.init) ?? "∞")
        return lines
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(room.isHost ? "Your choice" : "Host’s choice").font(.headline)
                Spacer()
                if let onEdit {
                    // Залитая капсула с карандашом: видно, что это кнопка.
                    Button(action: onEdit) {
                        Label("Edit", systemImage: "pencil")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(Color(.systemBackground))
                            .padding(.horizontal, 14).padding(.vertical, 7)
                            .background(Color.primary, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            Label(
                discover ? "New search" : "Collections",
                systemImage: discover ? "sparkles" : "square.stack.fill"
            )
            .font(.title3.bold())
            .contentTransition(.opacity)
            .frame(maxWidth: .infinity)

            if discover {
                if !genres.isEmpty {
                    FlowLayout(spacing: 8, centered: true) {
                        ForEach(genres) { genre in
                            Text("\(DiscoverOptions.genreEmoji(id: genre.id)) \(genre.name)")
                                .font(.subheadline.weight(.semibold))
                                .padding(.horizontal, 12).padding(.vertical, 8)
                                .background(Color.primary.opacity(0.14), in: Capsule())
                                .transition(.scale(scale: 0.6).combined(with: .opacity))
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
                ForEach(lines) { line in
                    HStack(alignment: .firstTextBaseline) {
                        Text(line.title).foregroundStyle(.secondary)
                        Spacer(minLength: 12)
                        Text(line.value).fontWeight(.semibold).multilineTextAlignment(.trailing)
                    }
                    .font(.subheadline)
                    .transition(.opacity.combined(with: .offset(y: 8)))
                }
            } else {
                Text("Everyone adds movies from their own collections after Start.")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .padding(16)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .padding(.horizontal, 16)
        .animation(.spring(response: 0.45, dampingFraction: 0.85), value: lines)
        .animation(.spring(response: 0.45, dampingFraction: 0.85), value: genres.map(\.id))
        .animation(.easeInOut(duration: 0.3), value: discover)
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
        RoomPage {
            RoomHeader(center: center, room: room)
        } content: {
            VStack(spacing: 20) {
                Image(systemName: "popcorn.fill").font(.system(size: 52)).foregroundStyle(.secondary)
                    .modifier(Appear())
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
            }
            .padding(.top, 80)
        } bottom: {
            RoomBottomButton(title: "Change my movies", dimmed: true) { editing = true }
            if room.isHost {
                RoomBottomButton(title: "Start voting now", disabled: room.poolCount == 0 || center.isBusy) {
                    Task { await center.advance() }
                }
            }
        }
    }

    private var chooser: some View {
        RoomPage {
            VStack(spacing: 0) {
                RoomHeader(center: center, room: room)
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
            }
        } content: {
            LazyVStack(alignment: .leading, spacing: 14) {
                if query.isEmpty {
                    if !extra.isEmpty {
                        sectionTitle("Added by search")
                        ForEach(extra) { movieRow($0) }
                    }
                    sectionTitle("Your collections")
                    if collections.isEmpty {
                        Text("No collections yet. Add movies with the search above, or skip.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    ForEach(collections) { collectionRow($0) }
                } else {
                    ForEach(found) { movieRow($0) }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .modifier(Appear(index: 1))
            .animation(.snappy, value: query.isEmpty)
        } bottom: {
            if picks.count > RoomRules.maxPicks {
                Text("Up to \(RoomRules.maxPicks) per person: only the first \(RoomRules.maxPicks) will be added.")
                    .font(.caption).foregroundStyle(.orange)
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

    private func sectionTitle(_ title: LocalizedStringKey) -> some View {
        Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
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

// MARK: - Таблица голосов и итоги

private struct RoomStandings: View {
    let center: RoomCenter
    let room: RoomState

    private var finished: Bool { room.status == .finished }
    /// В итогах считаются все, кто голосовал, даже если уже вышел.
    private var voters: Int { room.members.count }
    private var unanimous: [RoomMovie] { room.results.filter { $0.supporters?.count == voters } }
    /// Лидер, за которого есть хоть один голос.
    private var winner: RoomMovie? { room.results.first { $0.supporters?.isEmpty == false } }

    var body: some View {
        RoomPage {
            RoomHeader(center: center, room: room)
        } content: {
                LazyVStack(spacing: 12) {
                    VStack(spacing: 4) {
                        Text(finished ? "Tonight’s pick" : "Live results").font(.title2.bold())
                        Text(subtitle).font(.subheadline).foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .padding(.horizontal, 16)
                    .modifier(Appear())

                    if !finished {
                        RoomMembersRow(center: center, room: room, note: progress)
                    } else if let winner {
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
                        .modifier(Appear(index: 1))
                    }

                    ForEach(Array(room.results.enumerated()), id: \.element.id) { index, movie in
                        row(movie, place: index + 1)
                            .modifier(Appear(index: index + 2))
                    }
                }
                .padding(.vertical, 12)
                .animation(.snappy, value: room.results)
        } bottom: {
            if finished {
                if room.isHost {
                    RoomBottomButton(title: "New round", disabled: center.isBusy) { Task { await center.restart() } }
                } else {
                    Label("The host can start a new round", systemImage: "arrow.clockwise")
                        .font(.subheadline).foregroundStyle(.secondary)
                        .padding(.horizontal, 16).padding(.vertical, 12)
                        .glassCapsule()
                }
            } else if room.isHost {
                RoomBottomButton(title: "Finish for all", dimmed: true, disabled: center.isBusy) {
                    Task { await center.advance() }
                }
            }
        }
    }

    private func progress(_ member: RoomMember) -> (text: String, done: Bool) {
        let done = member.done == true
        if room.mode == .discover {
            let swiped = member.swiped ?? 0
            return done
                ? (String(localized: "Done · \(swiped)"), true)
                : (String(localized: "\(swiped) swiped"), false)
        }
        return done || member.remaining == 0
            ? (String(localized: "Done"), true)
            : (String(localized: "\(member.remaining) left"), false)
    }

    private var subtitle: String {
        if !finished { return String(localized: "Waiting for everyone to finish swiping…") }
        if winner == nil { return String(localized: "Nobody liked anything this time.") }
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
