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

private struct ProfileContent: View {
    @Bindable var model: ProfileViewModel
    @Environment(AppSession.self) private var session
    @State private var showSettings = false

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
                    bio
                    statsRow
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

    /// Подписчики, подписки и сохранения — три рамки одной ширины, числа и подписи по центру.
    private var statsRow: some View {
        HStack(spacing: 10) {
            NavigationLink(value: ProfileRoute.followList(user, .followers)) { statTile(model.followersCount, "Followers") }
                .buttonStyle(.plain)
            NavigationLink(value: ProfileRoute.followList(user, .following)) { statTile(model.followingCount, "Following") }
                .buttonStyle(.plain)
            statTile(model.totalSaves, "Saves")
        }
    }

    private func statTile(_ value: Int, _ title: LocalizedStringKey) -> some View {
        VStack(spacing: 2) {
            Text("\(value)").font(.title3.bold())
            Text(title).font(.caption).foregroundStyle(.secondary).lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color.primary.opacity(0.18), lineWidth: 1))
        .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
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
        favoritesButton
        if let later = model.watchLater { WatchLaterBlock(collection: later) }
        if let seen = model.watched { WatchedBlock(collection: seen) }
        collectionsSection
        reviewsSection
        if model.isMe { savedSection }
    }

    private var favoritesButton: some View {
        let list = model.favorites
        return NavigationLink(value: ProfileRoute.favorites(user)) {
            HStack(spacing: 12) {
                Image(systemName: "heart.fill").font(.title3).foregroundStyle(.pink)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Favorite movies").font(.headline)
                    Text(favoritesSubtitle(list)).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 8)
                HStack(spacing: -14) {
                    ForEach(Array(list.prefix(3).enumerated()), id: \.element.id) { index, fav in
                        PosterImage(path: fav.posterPath, title: fav.title, size: .w185, ratio: 1.0)
                            .frame(width: 34)
                            .overlay(Circle().stroke(Color(.systemBackground), lineWidth: 2))
                            .clipShape(Circle())
                            .zIndex(Double(3 - index))
                    }
                }
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity)
            .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Color.primary.opacity(0.1)))
        }
        .buttonStyle(.plain)
    }

    private func favoritesSubtitle(_ list: [FavoriteMovie]) -> String {
        if list.isEmpty {
            return model.isMe
                ? String(localized: "Add movies with the heart on a movie page")
                : String(localized: "Nothing here yet")
        }
        return list.prefix(3).map(\.title).joined(separator: ", ") + (list.count > 3 ? "…" : "")
    }

    private var collectionsSection: some View {
        let featured = model.featuredCollections
        return VStack(alignment: .leading, spacing: 16) {
            SectionLink(title: model.isMe ? "My collections" : "Collections", route: .collections(user))
            if featured.isEmpty {
                Text(
                    model.isMe
                        ? "Create your first collection on the Collections tab."
                        : "This user hasn't shared anything yet."
                )
                .foregroundStyle(.secondary).font(.subheadline)
            } else {
                ShowcaseList(model: model, collections: featured)
            }
        }
    }

    private var reviewsSection: some View {
        let list = model.featuredReviews
        return VStack(alignment: .leading, spacing: 12) {
            SectionLink(title: model.isMe ? "My reviews" : "Reviews", route: .reviews(user))
            if list.isEmpty {
                Text(model.isMe ? "Rate movies and write reviews on their pages." : "No reviews yet.")
                    .foregroundStyle(.secondary).font(.subheadline)
            } else {
                ForEach(list) { ReviewRow(review: $0, showMovie: true) }
            }
        }
    }

    // MARK: Сохранённые

    /// Чужие подборки, сохранённые себе; блок показывается, только если они есть.
    @ViewBuilder
    private var savedSection: some View {
        let list = model.savedCollections
        if !list.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Text("Saved collections").font(.headline).accessibilityAddTraits(.isHeader)
                LazyVStack(spacing: 16) {
                    ForEach(list) { SavedCollectionRow(collection: $0) }
                }
            }
        }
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

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(
                        "Your profile, collections, reviews and favorites will be permanently deleted from this device. This cannot be undone."
                    )
                }
                Section("Confirm with your password") {
                    SecureField("Password", text: $password).textContentType(.password)
                }
                Section {
                    Button("Delete account and all data", role: .destructive) {
                        do {
                            try session.deleteAccount(password: password)
                            dismiss()
                        } catch { errorMessage = userMessage(for: error) }
                    }
                    .disabled(password.isEmpty)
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
