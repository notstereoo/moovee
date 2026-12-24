import SwiftUI

/// Настройки комнаты (только у создателя): что свайпаем, фильтры или свои подборки, правила раунда.
struct RoomSettingsSheet: View {
    let center: RoomCenter
    let room: RoomState

    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppSession.self) private var session
    @State private var mode: RoomState.Mode
    @State private var limit: Limit
    @State private var guestsInvite: Bool
    @State private var collectionIDs: Set<UUID>

    /// Сколько карточек в раунде; `all` — без ограничения.
    private enum Limit: Int, CaseIterable, Identifiable {
        case all = 0, twenty = 20, thirty = 30, fifty = 50
        var id: Int { rawValue }
    }

    init(center: RoomCenter, room: RoomState) {
        self.center = center
        self.room = room
        _mode = State(initialValue: room.mode ?? .discover)
        _limit = State(initialValue: room.cardLimit.flatMap(Limit.init) ?? .all)
        _guestsInvite = State(initialValue: room.guestsInvite != false)
        _collectionIDs = State(initialValue: center.hostCollectionIDs)
    }

    private var collections: [MovieCollection] {
        guard let me = session.currentUser else { return [] }
        let repository = dependencies.collections
        let lists = [repository.existingWatchLater(of: me)].compactMap { $0 } + repository.collections(ownedBy: me)
        var seen: Set<UUID> = []
        return lists.filter { !$0.isWatched && !$0.items.isEmpty && seen.insert($0.id).inserted }
    }

    var body: some View {
        DiscoverFilterSheet(
            filter: room.settingsFilter ?? DiscoverFilter(),
            title: "Room settings",
            applyTitle: "Save",
            header: AnyView(sourceTabs),
            footer: AnyView(rules),
            showsFilters: mode == .discover,
            onApply: save
        )
    }

    private func save(_ filter: DiscoverFilter) {
        var seen: Set<Int> = []
        let picks = collections.filter { collectionIDs.contains($0.id) }
            .flatMap { $0.items.sorted { $0.position < $1.position }.map(Movie.init(item:)) }
            .filter { seen.insert($0.id).inserted }
        Task {
            await center.saveSettings(
                mode: mode, filter: filter, cardLimit: limit == .all ? nil : limit.rawValue, guestsInvite: guestsInvite,
                collectionIDs: collectionIDs, picks: picks)
        }
    }

    // MARK: Что свайпаем

    private var sourceTabs: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 10) {
                tab("New search", icon: "sparkles", value: .discover)
                tab("Collections", icon: "square.stack.fill", value: .collections)
            }
            Text(mode == .discover
                ? "Everyone swipes the same feed, picked by these filters."
                : "Choose your collections now. Others add theirs after Start.")
                .font(.footnote).foregroundStyle(.secondary)
                .contentTransition(.opacity)
            if mode == .collections {
                collectionList.transition(.opacity.combined(with: .offset(y: 14)))
            }
        }
        .animation(.spring(response: 0.4, dampingFraction: 0.86), value: mode)
        .sensoryFeedback(.selection, trigger: mode)
    }

    /// Выбранная вкладка залита, вторая — только контуром того же цвета.
    private func tab(_ title: LocalizedStringKey, icon: String, value: RoomState.Mode) -> some View {
        let on = mode == value
        return Button { mode = value } label: {
            Label(title, systemImage: icon)
                .font(.headline).lineLimit(1).minimumScaleFactor(0.8)
                .foregroundStyle(on ? Color(.systemBackground) : Color.primary)
                .frame(maxWidth: .infinity).frame(height: 48)
                .background(on ? Color.primary : .clear, in: Capsule())
                .overlay(Capsule().stroke(Color.primary, lineWidth: 1.5))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private var collectionList: some View {
        VStack(spacing: 12) {
            if collections.isEmpty {
                Text("No collections yet. You can add movies with search after Start.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            ForEach(Array(collections.enumerated()), id: \.element.id) { index, collection in
                row(collection).modifier(Appear(index: index))
            }
        }
    }

    private func row(_ collection: MovieCollection) -> some View {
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
                    .contentTransition(.symbolEffect(.replace))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }

    // MARK: Правила раунда

    private var rules: some View {
        VStack(alignment: .leading, spacing: 18) {
            if mode == .discover {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Cards per person").font(.headline)
                    PillPicker(selection: $limit, options: Limit.allCases) { option in
                        Text(option == .all ? "∞" : "\(option.rawValue)")
                    }
                }
            }
            Toggle("Guests can invite friends", isOn: $guestsInvite).font(.headline)
        }
        .modifier(Appear(index: 6))
    }
}
