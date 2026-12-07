import SwiftUI

/// Вкладка «Профиль»: собственный профиль в своём NavigationStack.
struct ProfileTab: View {
    @Environment(AppSession.self) private var session

    var body: some View {
        NavigationStack {
            if let me = session.currentUser {
                ProfileView(user: me).appDestinations()
            }
        }
    }
}

struct ProfileView: View {
    let user: UserAccount

    var body: some View {
        ViewModelHost(make: { $0.makeProfileViewModel(user: user) }) { ProfileContent(model: $0) }
    }
}

private enum ProfileSection: String, CaseIterable, Identifiable {
    case posts, collections, saved, watchLater
    var id: String { rawValue }
    var title: LocalizedStringKey {
        switch self {
        case .posts: "Posts"
        case .collections: "Collections"
        case .saved: "Saved"
        case .watchLater: "Watch later"
        }
    }
}

private struct ProfileContent: View {
    @Bindable var model: ProfileViewModel
    @Environment(AppSession.self) private var session
    @Environment(AppDependencies.self) private var dependencies
    @State private var showSettings = false
    @State private var section: ProfileSection = .collections

    private var user: UserAccount { model.user }
    /// Пока постер не выбран, пустого места сверху нет — сразу аватар.
    private var hasBanner: Bool { user.bannerChoice != nil }
    private let bannerHeight: CGFloat = 250
    private let avatarSize: CGFloat = 88

    var body: some View {
        if !model.isAvailable {
            ContentUnavailableView("Profile unavailable", systemImage: "person.slash")
        } else {
            content
        }
    }

    private var content: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if hasBanner { banner }
                VStack(alignment: .leading, spacing: 14) {
                    header
                    statsRow
                    bio
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)

                VStack(alignment: .leading, spacing: 24) {
                    if model.isContentHidden {
                        closedNotice
                    } else {
                        homeContent
                    }
                }
                .padding(16)
            }
        }
        .coordinateSpace(name: ProfileBanner.scrollSpace)
        .ignoresSafeArea(edges: hasBanner ? .top : [])
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbar {
            if model.isMe {
                ToolbarItem(placement: .primaryAction) {
                    Button { showSettings = true } label: { Image(systemName: "gearshape") }
                        .accessibilityLabel("Settings")
                }
            }
        }
        // Чужой профиль: обновляем копию с сервера.
        .task(id: model.user.id) {
            if !model.isMe { _ = try? await dependencies.directory?.sync(userID: model.user.id) }
        }
        .sheet(isPresented: $showSettings) { SettingsView() }
        .errorAlert($model.errorMessage)
    }

    // MARK: Шапка

    private var banner: some View {
        ProfileBanner(imagePath: user.bannerChoice?.imagePath, seed: user.username, height: bannerHeight, stretches: true)
    }

    /// Аватар чуть заходит на затухающий край постера; имя и @никнейм справа, по центру относительно аватара.
    private var header: some View {
        HStack(alignment: .center, spacing: 14) {
            AvatarView(user: user, size: avatarSize)
                .overlay(Circle().stroke(Color(.systemBackground), lineWidth: 4))
            VStack(alignment: .leading, spacing: 3) {
                Text(user.shownName)
                    .font(.title2.bold())
                    .lineLimit(2)
                Text("@\(user.username)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                if user.isDemo || model.isFriend {
                    HStack(spacing: 6) {
                        if user.isDemo {
                            badge(user.username == EditorialSeeder.username ? "Editorial" : "Demo profile", systemImage: "sparkles")
                        }
                        if model.isFriend { badge("Friends", systemImage: "person.2.fill") }
                    }
                    .padding(.top, 3)
                }
            }
            Spacer(minLength: 0)
            followButton
        }
        .padding(.top, hasBanner ? -avatarSize * 0.2 : 4)
    }

    private func badge(_ title: LocalizedStringKey, systemImage: String) -> some View {
        Label(title, systemImage: systemImage)
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(.thinMaterial, in: Capsule())
    }

    @ViewBuilder
    private var bio: some View {
        if !user.bio.isEmpty {
            Text(user.bio)
        } else if model.isMe {
            Text("Add a bio in Edit profile").foregroundStyle(.tertiary).font(.footnote)
        }
    }

    /// Подписчики, подписки и сохранения — крошечные овалы, как жанры у фильма; под аватаркой, по левому краю.
    private var statsRow: some View {
        HStack(spacing: 6) {
            NavigationLink(value: ProfileRoute.followList(user, .followers)) { statPill(model.followersCount, "Followers") }
                .buttonStyle(.plain)
            NavigationLink(value: ProfileRoute.followList(user, .following)) { statPill(model.followingCount, "Following") }
                .buttonStyle(.plain)
            statPill(model.totalSaves, "Saves")
            Spacer(minLength: 0)
        }
    }

    private func statPill(_ value: Int, _ title: LocalizedStringKey) -> some View {
        HStack(spacing: 4) {
            Text("\(value)").font(.caption.weight(.bold))
            Text(title).font(.caption).foregroundStyle(.secondary)
        }
        .lineLimit(1)
        .padding(.horizontal, 9).padding(.vertical, 4)
        .overlay(Capsule().stroke(Color.primary.opacity(0.25), lineWidth: 1))
        .contentShape(Capsule())
        .accessibilityElement(children: .combine)
    }

    /// Небольшая красная прямоугольная кнопка справа от имени; после подписки становится серой. С откликом.
    @ViewBuilder
    private var followButton: some View {
        if !model.isMe && model.canFollow {
            let following = model.isFollowing
            Button {
                model.toggleFollow()
            } label: {
                Text(following ? "Following" : "Follow")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(following ? Color.primary : .white)
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .background(
                        following ? Color(.systemGray4) : Color.red, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            .buttonStyle(.plain)
            .fixedSize()
            .sensoryFeedback(trigger: following) { _, now in now ? .success : .impact(weight: .light) }
            .accessibilityLabel(following ? "Unfollow" : "Follow")
        }
    }

    // MARK: Главная

    @ViewBuilder
    private var homeContent: some View {
        FavoritesCollectionCard(user: user, movies: model.favorites, people: model.favoritePeople, isMe: model.isMe)
        sectionPicker
        switch activeSection {
        case .posts: postsSection
        case .collections: collectionsSection
        case .saved: savedSection
        case .watchLater: watchLaterSection
        }
    }

    /// «Watch later» личный — у чужого профиля его нет.
    private var sections: [ProfileSection] {
        ProfileSection.allCases.filter { model.isMe || $0 != .watchLater }
    }

    private var activeSection: ProfileSection { sections.contains(section) ? section : .collections }

    /// Переключатель разделов: четыре (у чужого профиля три) «таблетки», выбранная залита.
    private var sectionPicker: some View {
        HStack(spacing: 6) {
            ForEach(sections) { item in
                let on = item == activeSection
                Button {
                    withAnimation(.snappy(duration: 0.25)) { section = item }
                } label: {
                    Text(item.title)
                        .font(.footnote.weight(on ? .bold : .medium))
                        .lineLimit(1).minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .foregroundStyle(on ? Color(.systemBackground) : .primary)
                        .background(on ? Color.primary : Color.primary.opacity(0.08), in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }

    /// Пока здесь отзывы и оценки; позже появятся обсуждения и опубликованные подборки.
    private var postsSection: some View {
        let list = model.reviews
        return VStack(alignment: .leading, spacing: 12) {
            if list.isEmpty {
                sectionHint(
                    model.isMe
                        ? "Your reviews, ratings and discussions will appear here. Rate a movie to get started."
                        : "No posts yet.")
            } else {
                LazyVStack(spacing: 12) { ForEach(list) { ReviewRow(review: $0, showMovie: true) } }
            }
        }
    }

    private var collectionsSection: some View {
        let list = model.collections
        return VStack(alignment: .leading, spacing: 18) {
            if model.isMe, let seen = model.watched { WatchedBlock(collection: seen) }
            if list.isEmpty {
                sectionHint(
                    model.isMe
                        ? "Create your first collection on the Collections tab."
                        : "This user hasn't shared anything yet.")
            } else {
                ShowcaseList(model: model, collections: list)
            }
        }
    }

    private var savedSection: some View {
        let list = model.savedCollections
        return VStack(alignment: .leading, spacing: 12) {
            if list.isEmpty {
                sectionHint(model.isMe ? "Collections you save from other people will appear here." : "No saved collections yet.")
            } else {
                ShowcaseList(model: model, collections: list)
            }
        }
    }

    private var watchLaterSection: some View {
        let items = model.watchLaterItems
        return VStack(alignment: .leading, spacing: 12) {
            if items.isEmpty {
                sectionHint("Movies you save for later will appear here.")
            } else {
                LazyVStack(alignment: .leading, spacing: 14) {
                    ForEach(items) { CompactMovieRow(movie: Movie(item: $0)) }
                }
            }
        }
    }

    private func sectionHint(_ text: LocalizedStringKey) -> some View {
        Text(text).foregroundStyle(.secondary).font(.subheadline).padding(.top, 4)
    }

    private var closedNotice: some View {
        ContentUnavailableView(
            "This profile is private", systemImage: "lock.fill",
            description: Text("This user has hidden their collections, favorite movies and reviews."))
    }
}

/// Строка сохранённой подборки: обложка слева, справа название, автор, число фильмов и описание.
private struct SavedCollectionRow: View {
    let collection: MovieCollection

    var body: some View {
        NavigationLink(value: collection) {
            HStack(alignment: .top, spacing: 14) {
                PosterImage(path: collection.coverPath, title: collection.title, size: .w342, ratio: 1.35)
                    .frame(width: 96)
                VStack(alignment: .leading, spacing: 4) {
                    Text(collection.title).font(.headline).lineLimit(2)
                    if let owner = collection.owner {
                        Text("by \(owner.shownName)").font(.subheadline).foregroundStyle(.secondary)
                    }
                    Text(filmsText(collection.items.count)).font(.caption).foregroundStyle(.secondary)
                    if !collection.details.isEmpty {
                        Text(collection.details).font(.footnote).foregroundStyle(.secondary).lineLimit(3)
                            .padding(.top, 2)
                    }
                }
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }
}

/// Необратимое удаление аккаунта: подтверждается паролем.
struct DeleteAccountView: View {
    @Environment(AppSession.self) private var session
    @Environment(\.dismiss) private var dismiss
    @State private var password = ""
    @State private var errorMessage: String?
    @State private var isBusy = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(
                        session.isCloud
                            ? "Your account, profile, collections, reviews and favorites will be permanently deleted. This cannot be undone."
                            : "Your profile, collections, reviews and favorites will be permanently deleted from this device. This cannot be undone."
                    )
                }
                Section("Confirm with your password") {
                    SecureField("Password", text: $password).textContentType(.password)
                }
                Section {
                    Button("Delete account and all data", role: .destructive) {
                        if session.isCloud {
                            isBusy = true
                            Task {
                                defer { isBusy = false }
                                do {
                                    try await session.deleteCloudAccount(password: password)
                                    dismiss()
                                } catch { errorMessage = userMessage(for: error) }
                            }
                            return
                        }
                        do {
                            try session.deleteAccount(password: password)
                            dismiss()
                        } catch { errorMessage = userMessage(for: error) }
                    }
                    .disabled(password.isEmpty || isBusy)
                }
            }
            .navigationTitle("Delete account")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
            .errorAlert($errorMessage)
        }
    }
}

/// Заголовок раздела со стрелкой: нажатие открывает экран со всем списком.
struct SectionLink: View {
    let title: LocalizedStringKey
    let route: ProfileRoute

    var body: some View {
        NavigationLink(value: route) {
            HStack(spacing: 5) {
                Text(title).font(.headline)
                Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(.secondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(.isHeader)
        .accessibilityHint("Shows all")
    }
}

/// Подборки карточками, одна под другой; всё выровнено по левому краю.
struct ShowcaseList: View {
    let model: ProfileViewModel
    let collections: [MovieCollection]

    var body: some View {
        LazyVStack(spacing: 18) {
            ForEach(Array(collections.enumerated()), id: \.element.id) { index, c in
                CollectionShowcaseCard(
                    collection: c, saves: model.saveCount(of: c), showsSave: model.canSave(c),
                    isSaved: model.isSaved(c), mirrored: index % 2 == 1, onToggleSave: { model.toggleSave(c) })
            }
        }
    }
}
