import SwiftUI

/// Вкладка «Feed»: вторая лента — посты друзей (Following) и рекомендации (Discover).
struct PostsTab: View {
    var body: some View {
        NavigationStack {
            ViewModelHost(make: { $0.makePostsFeedViewModel() }) { PostsFeedContent(model: $0) }
        }
    }
}

private struct PostsFeedContent: View {
    @Bindable var model: PostsFeedViewModel
    /// Окно комментариев открывается отсюда, а не из строки ленты: перезагрузка ленты его не закрывает.
    @State private var commented: FeedPost?
    @State private var composer: ComposerKind?

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
            ScreenTitle(title: "Feed").padding(.top, -1)
            GlassSegmented(
                selection: Binding(get: { model.mode }, set: { model.switchMode(to: $0) }),
                options: [FeedMode.discover, .following]
            ) { mode in
                switch mode {
                case .discover: Text("Discover")
                case .following: Text("Following")
                }
            }
            .padding(.horizontal)
            switch model.phase {
            case .loading:
                ProgressView().frame(maxWidth: .infinity).padding(.top, 80)
            case .failed(let message):
                ErrorStateView(message: message) { Task { await model.load() } }.padding(.top, 60)
            case .loaded:
                if model.posts.isEmpty {
                    empty.padding(.top, 60)
                } else {
                    // Посты без рамок, друг за другом; разделяет их только тонкая линия.
                    LazyVStack(spacing: 0) {
                        ForEach(model.posts) { post in
                            PostRow(
                                post: post, isMine: post.authorID == model.currentUserID,
                                onLike: { model.toggleLike(post) }, onComments: { commented = post },
                                onReport: { model.report(post, reason: $0) }, onDelete: { model.delete(post) })
                            Divider()
                        }
                    }
                }
            }
            }
        }
        .refreshable { await model.load() }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .navigationBar)
        .pinnedButton {
            Menu {
                Button("Publish a collection", systemImage: "rectangle.stack") { composer = .collection }
                Button("Write a post", systemImage: "square.and.pencil") { composer = .post }
                Button("Rate a movie", systemImage: "star") { composer = .review }
            } label: {
                Image(systemName: "plus").font(.title2).foregroundStyle(Color.primary)
                    .frame(width: 44, height: 44).glassCircle()
            }
            .accessibilityLabel("New post")
        }
        .sheet(item: $composer) { PostComposerSheet(kind: $0) }
        .task(id: model.revisionKey) { await model.load() }
        .errorAlert($model.errorMessage)
        .sheet(item: $commented) { CommentsSheet(post: $0) }
        .appDestinations()
    }

    @ViewBuilder
    private var empty: some View {
        if model.mode == .following {
            ContentUnavailableView(
                "Nothing here yet", systemImage: "person.2",
                description: Text("Follow people to see the collections and reviews they publish. Discover shows posts from everyone."))
        } else {
            ContentUnavailableView(
                "No posts to discover", systemImage: "sparkles",
                description: Text("Published collections and reviews from other people will show up here."))
        }
    }
}

// MARK: - Посты в профиле

/// Раздел Posts профиля: всё выглядит как посты общей ленты, включая ещё не опубликованные оценки.
struct ProfilePostsSection: View {
    let user: UserAccount
    let reviews: [Review]
    let isMe: Bool

    var body: some View {
        ViewModelHost(make: {
            let model = $0.makePostsFeedViewModel()
            model.authorID = user.id
            return model
        }) { Content(model: $0, user: user, reviews: reviews, isMe: isMe) }
    }

    private struct Content: View {
        @Bindable var model: PostsFeedViewModel
        let user: UserAccount
        let reviews: [Review]
        let isMe: Bool
        @State private var commented: FeedPost?
        @Environment(AppDependencies.self) private var dependencies
        @Environment(AppSession.self) private var session

        /// Опубликованные посты и остальные оценки в виде таких же постов; опубликованное не повторяется.
        private var entries: [(post: FeedPost, review: Review?)] {
            let published = Set(model.posts.compactMap { $0.review?.movieID })
            let rest = reviews.filter { !published.contains($0.movieID) }.map { review in
                (
                    post: FeedPost(
                        id: review.id, authorID: user.id, authorUsername: user.username, authorName: user.shownName,
                        kind: .review, caption: "", createdAt: review.createdAt, collection: nil,
                        review: ReviewSnapshot(review), likeCount: 0, isLiked: false, commentCount: 0),
                    review: Optional(review))
            }
            return (model.posts.map { (post: $0, review: Review?.none) } + rest)
                .sorted { $0.post.createdAt > $1.post.createdAt }
        }

        var body: some View {
            VStack(alignment: .leading, spacing: 0) {
                if entries.isEmpty {
                    if model.phase == .loading {
                        ProgressView().frame(maxWidth: .infinity).padding(.top, 20)
                    } else {
                        Text(isMe ? "Your reviews, ratings and published collections will appear here." : "No posts yet.")
                            .font(.subheadline).foregroundStyle(.secondary).padding(.horizontal, 16)
                    }
                }
                if case .failed(let message) = model.phase {
                    Text(message).font(.footnote).foregroundStyle(.secondary).padding(.horizontal, 16)
                }
                LazyVStack(spacing: 0) {
                    ForEach(entries, id: \.post.id) { entry in
                        row(entry.post, unpublished: entry.review)
                        Divider()
                    }
                }
            }
            .task(id: model.revisionKey) { await model.load() }
            .errorAlert($model.errorMessage)
            .sheet(item: $commented) { CommentsSheet(post: $0) }
        }

        private func row(_ post: FeedPost, unpublished review: Review?) -> some View {
            let notYet = {
                ToastCenter.shared.show(
                    isMe
                        ? String(localized: "Publish it to the feed to get likes and comments")
                        : String(localized: "This rating isn't published to the feed"))
            }
            return PostRow(
                post: post, isMine: post.authorID == model.currentUserID,
                onLike: { if review == nil { model.toggleLike(post) } else { notYet() } },
                onComments: { if review == nil { commented = post } else { notYet() } },
                onReport: { model.report(post, reason: $0) }, onDelete: { model.delete(post) },
                onPublish: review.flatMap { review in isMe ? { publish(review) } : nil },
                isUnpublished: review != nil)
        }

        private func publish(_ review: Review) {
            guard let me = session.currentUser else { return }
            Task {
                do {
                    try await dependencies.posts.publish(review: review, caption: "", as: me)
                    ToastCenter.shared.show(String(localized: "Review published"))
                } catch {
                    model.errorMessage = userMessage(for: error)
                }
            }
        }
    }
}

// MARK: - Пост

struct PostRow: View {
    let post: FeedPost
    let isMine: Bool
    var onLike: () -> Void
    var onComments: () -> Void
    var onReport: (ReportReason) -> Void
    var onDelete: () -> Void
    /// Задано у оценки, которой ещё нет в ленте: выглядит как пост, а в меню есть «Publish to feed».
    var onPublish: (() -> Void)? = nil
    var isUnpublished = false
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppSession.self) private var session
    @State private var confirmDelete = false
    @State private var chooseReason = false

    private var author: UserAccount? { dependencies.posts.author(id: post.authorID) }
    /// Фильм, о котором пост (тема или оценка).
    private var movieSubject: MovieSnapshot? {
        if let topic = post.topic { return topic }
        return post.review.map {
            MovieSnapshot(movieID: $0.movieID, title: $0.title, year: $0.year, posterPath: $0.posterPath)
        }
    }

    /// Текст поста: подпись; у оценки без подписи — текст самого отзыва. Пустой текст не показывается.
    private var bodyText: String? {
        let text = !post.caption.isEmpty ? post.caption : (post.review?.text ?? "")
        return text.isEmpty ? nil : text
    }

    private var localCollection: MovieCollection? {
        post.collection.flatMap { dependencies.posts.collection(id: $0.collectionID) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            if let movie = movieSubject {
                PostMovieLine(movie: movie, rating: post.review?.rating)
            }
            if let text = bodyText {
                Text(text).font(.body).fixedSize(horizontal: false, vertical: true)
            }
            content
            footer
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .confirmationDialog("Delete this post?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive, action: onDelete)
            Button("Cancel", role: .cancel) {}
        }
        .confirmationDialog("Why are you reporting this post?", isPresented: $chooseReason, titleVisibility: .visible) {
            ForEach(ReportReason.allCases) { reason in
                Button(String(localized: reason.title)) { onReport(reason) }
            }
            Button("Cancel", role: .cancel) {}
        }
    }

    // MARK: Шапка

    private var header: some View {
        HStack(spacing: 10) {
            authorLink
            Spacer(minLength: 8)
            Menu {
                // Заглушка: отправка постов появится позже.
                Button("Share", systemImage: "square.and.arrow.up") {
                    ToastCenter.shared.show(String(localized: "Sharing posts is coming soon"))
                }
                if isUnpublished {
                    if let onPublish { Button("Publish to feed", systemImage: "paperplane", action: onPublish) }
                } else if isMine {
                    Button("Delete post", systemImage: "trash", role: .destructive) { confirmDelete = true }
                } else {
                    Button("Report", systemImage: "flag", role: .destructive) { chooseReason = true }
                }
            } label: {
                Image(systemName: "ellipsis").font(.body.weight(.semibold)).foregroundStyle(Color.secondary)
                    .frame(width: 34, height: 34).contentShape(Rectangle())
            }
            .accessibilityLabel("Post actions")
        }
    }

    @ViewBuilder
    private var authorLink: some View {
        let label = HStack(spacing: 10) {
            AvatarView(name: post.authorName, imageData: author?.avatarData, size: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(post.authorName).font(.subheadline.weight(.semibold)).lineLimit(1)
                Text("@\(post.authorUsername) · \(PostRules.ageText(of: post.createdAt))")
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
        }
        if let author {
            NavigationLink(value: author) { label }.buttonStyle(.plain)
        } else {
            label
        }
    }

    // MARK: Содержимое

    @ViewBuilder
    private var content: some View {
        if let c = post.collection {
            VStack(alignment: .leading, spacing: 8) {
                Label("Published a collection", systemImage: "rectangle.stack.fill")
                    .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                PostCollectionCard(snapshot: c, local: localCollection)
            }
        }
    }

    // MARK: Низ: лайки и комментарии

    private var footer: some View {
        HStack(spacing: 22) {
            Button(action: onLike) {
                HStack(spacing: 6) {
                    Image(systemName: post.isLiked ? "heart.fill" : "heart")
                        .foregroundStyle(post.isLiked ? Color.pink : .primary)
                        .contentTransition(.symbolEffect(.replace))
                    Text("\(post.likeCount)").font(.subheadline.weight(.medium)).monospacedDigit()
                }
                .font(.title3)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .sensoryFeedback(trigger: post.isLiked) { _, now in now ? .success : .impact(weight: .light) }
            .accessibilityLabel(post.isLiked ? "Unlike" : "Like")
            .accessibilityValue("\(post.likeCount)")
            Button(action: onComments) {
                HStack(spacing: 6) {
                    Image(systemName: "bubble.right")
                    Text("\(post.commentCount)").font(.subheadline.weight(.medium)).monospacedDigit()
                }
                .font(.title3)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Comments")
            .accessibilityValue("\(post.commentCount)")
            Spacer()
        }
    }
}

// MARK: - Фильм в посте

/// Компактная строка: мелкая обложка, название заголовком и стрелка. У оценки ниже сразу звёзды.
private struct PostMovieLine: View {
    let movie: MovieSnapshot
    let rating: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            NavigationLink(value: movie.movie) {
                HStack(spacing: 10) {
                    PosterImage(path: movie.posterPath, title: movie.title, size: .w185)
                        .frame(width: 30)
                        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                    Text(movie.title).font(.headline).lineLimit(2).multilineTextAlignment(.leading)
                    Spacer(minLength: 4)
                    Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens the movie")
            if let rating {
                HStack(spacing: 1) {
                    ForEach(ReviewRules.ratingRange, id: \.self) { value in
                        Image(systemName: value <= rating ? "star.fill" : "star")
                            .font(.system(size: 12))
                            .foregroundStyle(value <= rating ? Color.yellow : .secondary.opacity(0.5))
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Rated \(rating) of 10")
            }
        }
    }
}

// MARK: - Карточка подборки в посте

/// Та же витрина, что в профиле и поиске, с кнопкой сохранения на самой карточке. Если подборки на устройстве нет,
/// показывается её снимок в тех же размерах (без перехода).
private struct PostCollectionCard: View {
    let snapshot: CollectionSnapshot
    let local: MovieCollection?
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppSession.self) private var session

    var body: some View {
        if let local {
            let _ = dependencies.social.revision
            let me = session.currentUser
            CollectionShowcaseCard(
                collection: local, saves: dependencies.social.saveCount(of: local),
                showsSave: me != nil && local.owner?.id != me?.id,
                isSaved: me.map { dependencies.social.isSaved(local, by: $0) } ?? false,
                onToggleSave: {
                    guard let me else { return }
                    do {
                        try dependencies.social.setSaved(!dependencies.social.isSaved(local, by: me), local, as: me)
                    } catch { ToastCenter.shared.show(userMessage(for: error)) }
                })
        } else {
            snapshotCard
        }
    }

    private var snapshotCard: some View {
        let theme = CollectionTheme.resolve(themeID: snapshot.themeID, title: snapshot.title)
        return HStack(spacing: 16) {
            PosterFan(
                paths: snapshot.posterPaths.isEmpty ? [nil] : snapshot.posterPaths.prefix(5).map { Optional($0) },
                title: snapshot.title, mainWidth: 80)
            VStack(alignment: .leading, spacing: 5) {
                Text(snapshot.title).font(.title3.bold()).lineLimit(2)
                Text(filmsText(snapshot.filmCount)).font(.caption.weight(.medium)).foregroundStyle(.primary.opacity(0.7))
                if !snapshot.details.isEmpty {
                    Text(snapshot.details).font(.footnote).foregroundStyle(.primary.opacity(0.78)).lineLimit(2)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .padding(14)
        .frame(maxWidth: .infinity)
        .frame(height: CollectionShowcaseCard.height)
        .background { AnimatedThemeBackground(theme: theme, seed: snapshot.collectionID) }
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
    }
}

// MARK: - Карточка отзыва в посте

struct PostReviewCard: View {
    let snapshot: ReviewSnapshot

    var body: some View {
        NavigationLink(value: snapshot.movie) {
            HStack(alignment: .top, spacing: 16) {
                PosterImage(path: snapshot.posterPath, title: snapshot.title, size: .w185)
                    .frame(width: 92)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .shadow(color: .black.opacity(0.4), radius: 8, y: 4)
                VStack(alignment: .leading, spacing: 8) {
                    Text(snapshot.title).font(.headline).lineLimit(2)
                    if let year = snapshot.year { Text(year).font(.caption).foregroundStyle(.white.opacity(0.7)) }
                    HStack(alignment: .firstTextBaseline, spacing: 2) {
                        Text("\(snapshot.rating)").font(.system(size: 34, weight: .bold, design: .rounded))
                        Text("/10").font(.subheadline.weight(.semibold)).foregroundStyle(.white.opacity(0.7))
                    }
                    HStack(spacing: 1) {
                        ForEach(ReviewRules.ratingRange, id: \.self) { value in
                            Image(systemName: value <= snapshot.rating ? "star.fill" : "star")
                                .font(.system(size: 11))
                                .foregroundStyle(value <= snapshot.rating ? Color.yellow : .white.opacity(0.4))
                        }
                    }
                    if !snapshot.text.isEmpty {
                        Text(snapshot.text).font(.subheadline).lineLimit(6).foregroundStyle(.white.opacity(0.92))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .foregroundStyle(.white)
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { backdrop }
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens the movie")
    }

    /// Размытый постер как фон, затемнённый, чтобы текст читался.
    private var backdrop: some View {
        ZStack {
            LinearGradient(colors: [Color(white: 0.22), Color(white: 0.06)], startPoint: .top, endPoint: .bottom)
            if let url = TMDBImage.url(snapshot.posterPath, .w185) {
                RemoteImage(url: url) { Color.clear }
                    .blur(radius: 36)
                    .scaleEffect(1.6)
            }
            Color.black.opacity(0.45)
        }
        .clipped()
    }
}

// MARK: - Публикация подборки

/// Окно «Опубликовать подборку»: подпись к посту. Закрытая подборка при публикации становится открытой.
struct PublishCollectionSheet: View {
    let collection: MovieCollection
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppSession.self) private var session
    @Environment(\.dismiss) private var dismiss
    @State private var caption = ""
    @State private var isBusy = false
    @State private var errorMessage: String?

    private var remaining: Int { PostRules.maxCaptionLength - caption.count }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 12) {
                        PosterImage(path: collection.coverPath, title: collection.title, size: .w185, ratio: 1.0)
                            .frame(width: 48)
                        VStack(alignment: .leading) {
                            Text(collection.title).font(.headline)
                            Text(filmsText(collection.items.count)).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                Section {
                    TextField("Say something about this collection (optional)", text: $caption, axis: .vertical)
                        .lineLimit(3...8)
                } header: {
                    Text("Caption")
                } footer: {
                    Text("Characters left: \(remaining)").foregroundStyle(remaining < 0 ? Color.red : .secondary)
                }
                Section {
                } footer: {
                    Text(
                        collection.isPublic
                            ? "Your followers will see this post, and it can show up in recommendations."
                            : "This collection is private. Publishing makes it public so everyone can see it.")
                }
            }
            .navigationTitle("Publish collection")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Publish") { Task { await publish() } }.disabled(isBusy || remaining < 0)
                }
            }
            .errorAlert($errorMessage)
        }
        .presentationDetents([.medium, .large])
    }

    private func publish() async {
        guard let me = session.currentUser else { return }
        isBusy = true
        defer { isBusy = false }
        do {
            if !collection.isPublic {
                try dependencies.collections.update(
                    collection, title: collection.title, details: collection.details, isPublic: true, as: me)
            }
            try await dependencies.posts.publish(collection: collection, caption: caption, as: me)
            ToastCenter.shared.show(String(localized: "Collection published"))
            dismiss()
        } catch {
            errorMessage = userMessage(for: error)
        }
    }
}
