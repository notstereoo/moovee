import SwiftUI

/// Вкладка «Профиль»: собственный профиль в своём NavigationStack.
struct ProfileTab: View {
    @Environment(AppSession.self) private var session

    var body: some View {
        NavigationStack {
            if let me = session.currentUser {
                ProfileView(user: me, isTabRoot: true).appDestinations()
            }
        }
    }
}

struct ProfileView: View {
    let user: UserAccount
    /// Корень вкладки «Profile». Открытый из другого экрана профиль (даже свой) показывает кнопку «назад».
    var isTabRoot = false

    var body: some View {
        ViewModelHost(make: { $0.makeProfileViewModel(user: user) }) { ProfileContent(model: $0, isTabRoot: isTabRoot) }
    }
}

private enum ProfileSection: String, CaseIterable, Identifiable {
    case collections, reviews
    var id: String { rawValue }
    var title: LocalizedStringKey {
        switch self {
        case .collections: "Collections"
        case .reviews: "Reviews"
        }
    }
}

private struct ProfileContent: View {
    @Bindable var model: ProfileViewModel
    let isTabRoot: Bool
    @Environment(AppSession.self) private var session
    @Environment(AppDependencies.self) private var dependencies
    @State private var showSettings = false
    @State private var section: ProfileSection = .collections
    @State private var depth: CGFloat = 0
    @State private var reportTarget: ReportTarget?
    @State private var confirmBlock = false
    @State private var blockError: String?

    private var user: UserAccount { model.user }
    private var isBlocked: Bool { !model.isMe && dependencies.moderation.isBlocked(user.id) }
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
                    if !isBlocked { followButton }
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)

                VStack(alignment: .leading, spacing: 24) {
                    if isBlocked {
                        blockedNotice
                    } else if model.isContentHidden {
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
        // Свой профиль: панели нет, кнопка настроек стоит там же, где «+» в Collections и фильтр на Home.
        .toolbar(model.isMe && isTabRoot ? .hidden : .automatic, for: .navigationBar)
        // Мягкий верх, как на Home: в покое его нет, при прокрутке проявляется понемногу. Стоит до кнопки, чтобы не размывать её.
        .reportsScrollDepth($depth)
        .softTopEdge(strength: min(1, max(0, (depth - 6) / 50)), height: 110)
        .overlay(alignment: .topTrailing) {
            if model.isMe && isTabRoot {
                HeaderCircleButton(systemImage: "gearshape", label: "Settings") { showSettings = true }
                    .overlay(alignment: .topTrailing) {
                        if (dependencies.collaboration?.unreadCount ?? 0) > 0 {
                            Circle().fill(.red).frame(width: 10, height: 10)
                                // Отступ кнопки (16) плюс немного внутрь круга.
                                .padding(.trailing, 19).padding(.top, 3)
                                .allowsHitTesting(false)
                        }
                    }
            }
        }
        .keepsFollowsFresh(model.isMe ? model.user.id : nil)
        // Чужой профиль: обновляем копию с сервера.
        .task(id: model.user.id) {
            await model.loadLikes()
            if !model.isMe { _ = try? await dependencies.directory?.sync(userID: model.user.id) }
        }
        .toolbar {
            if !model.isMe {
                ToolbarItem(placement: .topBarTrailing) { moreMenu }
            }
        }
        .sheet(isPresented: $showSettings) { SettingsView() }
        .reportSheet($reportTarget)
        .confirmationDialog("Block @\(user.username)?", isPresented: $confirmBlock, titleVisibility: .visible) {
            Button("Block", role: .destructive) { setBlocked(true) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("You won't see each other's reviews, comments or collections, and you'll stop following each other.")
        }
        .errorAlert($blockError)
        .errorAlert($model.errorMessage)
    }

    /// Троеточие справа сверху в чужом профиле: поделиться и пожаловаться.
    private var moreMenu: some View {
        Menu {
            ShareLink(item: TitleLink.shareText(for: user), preview: SharePreview(user.shownName)) {
                Label("Share profile", systemImage: "square.and.arrow.up")
            }
            // Демо- и редакционные профили существуют только на устройстве.
            if !user.isDemo {
                if dependencies.moderation.canReport {
                    Button("Report", systemImage: "exclamationmark.bubble") {
                        reportTarget = ReportTarget(kind: .profile, id: user.id)
                    }
                }
                if isBlocked {
                    Button("Unblock", systemImage: "hand.raised.slash") { setBlocked(false) }
                } else {
                    Button("Block", systemImage: "hand.raised", role: .destructive) { confirmBlock = true }
                }
            }
        } label: {
            Image(systemName: "ellipsis")
        }
        .accessibilityLabel("More")
    }

    private var blockedNotice: some View {
        VStack(spacing: 12) {
            ContentUnavailableView(
                "You blocked this user", systemImage: "hand.raised",
                description: Text("Their reviews and collections are hidden."))
            Button("Unblock") { setBlocked(false) }.buttonStyle(.bordered)
        }
        .frame(maxWidth: .infinity)
    }

    private func setBlocked(_ blocked: Bool) {
        let moderation = dependencies.moderation
        Task {
            do {
                if blocked {
                    try await moderation.block(BlockedUser(id: user.id, username: user.username, name: user.shownName))
                    // Сервер снимает подписки в обе стороны; свою копию убираем сразу.
                    if let me = session.currentUser { try? dependencies.social.unfollow(user, as: me) }
                } else {
                    try await moderation.unblock(user.id)
                }
            } catch {
                blockError = userMessage(for: error)
            }
        }
    }

    // MARK: Шапка

    private var favoritesButton: some View {
        FavoritesButton(
            user: user, films: model.favorites.count,
            people: model.favoritePeople.count + model.favoriteDirectors.count)
    }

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
                    // Не помещаются в ряд рядом с кнопкой Favorites — встают друг под другом.
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 6) { badges }
                        VStack(alignment: .leading, spacing: 4) { badges }
                    }
                    .padding(.top, 3)
                }
            }
            Spacer(minLength: 0)
            if !model.isContentHidden && !isBlocked {
                favoritesButton
            }
        }
        // Без постера в своём профиле шапка не должна залезать под шестерёнку.
        .padding(.top, hasBanner ? -avatarSize * 0.2 : model.isMe && isTabRoot ? 44 : 4)
    }

    @ViewBuilder
    private var badges: some View {
        if user.isDemo {
            badge(user.username == EditorialSeeder.username ? "Editorial" : "Demo profile", systemImage: "sparkles")
        }
        if model.isFriend { badge("Friends", systemImage: "person.2.fill") }
    }

    private func badge(_ title: LocalizedStringKey, systemImage: String) -> some View {
        Label(title, systemImage: systemImage)
            .font(.caption.weight(.semibold))
            .lineLimit(1)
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
            statPill(model.totalLikes, "Likes")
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

    /// Красная кнопка во всю ширину под описанием; после подписки становится серой. С откликом.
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
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .background(
                        following ? Color(.systemGray4) : Color.red, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            .buttonStyle(.plain)
            .sensoryFeedback(trigger: following) { _, now in now ? .success : .impact(weight: .light) }
            .accessibilityLabel(following ? "Unfollow" : "Follow")
        }
    }

    // MARK: Главная

    @ViewBuilder
    private var homeContent: some View {
        sectionPicker
        switch section {
        case .collections: collectionsSection
        case .reviews: ProfileReviewsSection(reviews: model.reviews, isMe: model.isMe).padding(.horizontal, -16)
        }
    }

    private var sectionPicker: some View {
        PillPicker(selection: $section, options: ProfileSection.allCases) { Text($0.title) }
    }

    private var collectionsSection: some View {
        let list = model.collections
        return VStack(alignment: .leading, spacing: 18) {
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

    private func sectionHint(_ text: LocalizedStringKey) -> some View {
        Text(text).foregroundStyle(.secondary).font(.subheadline).padding(.top, 4)
    }

    private var closedNotice: some View {
        ContentUnavailableView(
            "This profile is private", systemImage: "lock.fill",
            description: Text("This user has hidden their collections, favorite movies and reviews."))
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
