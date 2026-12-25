import SwiftUI

// MARK: - Лайки и комментарии

/// Ряд под подборкой: лайк и комментарии. Показывает кэш и при каждом появлении перечитывает сервер.
struct EngagementBar: View {
    let target: EngagementTarget
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppSession.self) private var session
    @State private var showComments = false
    /// Отклик только на нажатие: смена `isLiked` после загрузки с сервера не должна вибрировать.
    @State private var likeTaps = 0
    @State private var unlikeTaps = 0

    var body: some View {
        _ = dependencies.engagement.revision
        let summary = dependencies.engagement.summary(for: target, viewer: session.currentUser)
        return HStack(spacing: 22) {
            Button { toggleLike(summary) } label: {
                HStack(spacing: 6) {
                    Image(systemName: summary.isLiked ? "heart.fill" : "heart")
                        .foregroundStyle(summary.isLiked ? Color.pink : .primary)
                        .contentTransition(.symbolEffect(.replace))
                    Text("\(summary.likes)").font(.subheadline.weight(.medium)).monospacedDigit()
                }
                .font(.title3).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .sensoryFeedback(.success, trigger: likeTaps)
            .sensoryFeedback(.impact(weight: .light), trigger: unlikeTaps)
            .accessibilityLabel(summary.isLiked ? "Unlike" : "Like")
            .accessibilityValue("\(summary.likes)")
            Button { showComments = true } label: {
                HStack(spacing: 6) {
                    Image(systemName: "bubble.right")
                    Text("\(summary.comments)").font(.subheadline.weight(.medium)).monospacedDigit()
                }
                .font(.title3).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Comments")
            .accessibilityValue("\(summary.comments)")
            Spacer()
        }
        .task(id: target) { dependencies.engagement.reload(target) }
        .sheet(isPresented: $showComments) { TargetCommentsSheet(target: target) }
    }

    private func toggleLike(_ summary: EngagementSummary) {
        guard let me = session.currentUser else { return }
        let liked = !summary.isLiked
        if liked { likeTaps += 1 } else { unlikeTaps += 1 }
        Task {
            do { try await dependencies.engagement.setLiked(liked, target, as: me) } catch {
                ToastCenter.shared.show(userMessage(for: error))
            }
        }
    }

}

/// Окно комментариев к подборке: всплывает на полэкрана, свайпом вверх раскрывается почти целиком.
/// Полупрозрачное и без затемнения — подборка под ним остаётся видна.
struct TargetCommentsSheet: View {
    let target: EngagementTarget
    /// Не `.large`: на весь экран система делает окно непрозрачным и отодвигает страницу назад.
    private static let tall = PresentationDetent.fraction(0.93)

    var body: some View {
        ViewModelHost(make: { $0.makeTargetCommentsViewModel(target) }) { Content(model: $0) }
            .presentationDetents([.medium, Self.tall])
            .presentationDragIndicator(.visible)
            .presentationBackgroundInteraction(.enabled(upThrough: Self.tall))
            .presentationBackground { Rectangle().fill(.ultraThinMaterial).opacity(0.9) }
    }

    private struct Content: View {
        @Bindable var model: TargetCommentsViewModel
        @Environment(AppDependencies.self) private var dependencies
        @Environment(AppSession.self) private var session
        @State private var reportTarget: ReportTarget?

        private func canReport(_ comment: PostComment) -> Bool {
            dependencies.moderation.canReport && comment.authorID != session.currentUser?.id
        }
        @Environment(\.dismiss) private var dismiss

        var body: some View {
            NavigationStack {
                Group {
                    switch model.phase {
                    case .loading:
                        ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                    case .failed(let message):
                        ErrorStateView(message: message) { Task { await model.load() } }
                    case .loaded:
                        if model.comments.isEmpty {
                            ContentUnavailableView(
                                "No comments yet", systemImage: "bubble.right", description: Text("Be the first to comment."))
                        } else {
                            List(model.comments.filter { !dependencies.moderation.isBlocked($0.authorID) }) { comment in
                                row(comment).listRowBackground(Color.clear).swipeActions {
                                    if model.canDelete(comment) {
                                        Button("Delete", systemImage: "trash", role: .destructive) {
                                            Task { await model.delete(comment) }
                                        }
                                    }
                                    if canReport(comment) {
                                        Button("Report", systemImage: "exclamationmark.bubble") {
                                            reportTarget = ReportTarget(kind: .comment, id: comment.id)
                                        }
                                        .tint(.orange)
                                    }
                                }
                            }
                            .listStyle(.plain)
                            .scrollContentBackground(.hidden)
                            .scrollDismissesKeyboard(.interactively)
                        }
                    }
                }
                .navigationTitle("Comments")
                .navigationBarTitleDisplayMode(.inline)
                .toolbarBackground(.hidden, for: .navigationBar)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
                .safeAreaInset(edge: .bottom) { inputBar }
                .errorAlert($model.errorMessage)
                .reportSheet($reportTarget)
                .modifier(ClearNavigationBackground())
            }
            .task { await model.load() }
        }

        private func row(_ comment: PostComment) -> some View {
            HStack(alignment: .top, spacing: 10) {
                avatar(comment)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(comment.authorName).font(.subheadline.weight(.semibold)).lineLimit(1)
                        Text(PostRules.ageText(of: comment.createdAt)).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Text(comment.text).font(.subheadline).fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .accessibilityElement(children: .combine)
        }

        private func avatar(_ comment: PostComment) -> some View {
            RemoteImage(url: comment.avatarURL) {
                AvatarView(name: comment.authorName, imageData: comment.avatarData, size: 34)
            }
            .frame(width: 34, height: 34)
            .clipShape(Circle())
            .accessibilityHidden(true)
        }

        private var inputBar: some View {
            HStack(alignment: .bottom, spacing: 10) {
                TextField("Add a comment", text: $model.draft, axis: .vertical)
                    .lineLimit(1...5)
                    .padding(.horizontal, 14).padding(.vertical, 9)
                    .background(Color.primary.opacity(0.1), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                Button { Task { await model.send() } } label: {
                    Image(systemName: "arrow.up.circle.fill").font(.system(size: 32))
                }
                .disabled(!model.canSend)
                .accessibilityLabel("Send comment")
            }
            .padding(.horizontal, 16).padding(.vertical, 8)
        }
    }
}

/// Без этого NavigationStack в окне заливает его сплошным серым поверх размытия.
private struct ClearNavigationBackground: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 18.0, *) {
            content.containerBackground(.clear, for: .navigation)
        } else {
            content
        }
    }
}

// MARK: - Отзыв

/// Рамка с фильмом: мелкая обложка, название и справа звезда с оценкой «8/10»; нажатие открывает фильм.
/// У поста-темы без оценки справа стрелка.
struct ReviewMovieFrame: View {
    let movie: MovieSnapshot
    var rating: Int?

    var body: some View {
        NavigationLink(value: movie.movie) {
            HStack(spacing: 12) {
                PosterImage(path: movie.posterPath, title: movie.title, size: .w185)
                    .frame(width: 34)
                    .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(movie.title).font(.headline).lineLimit(2).multilineTextAlignment(.leading)
                    if let year = movie.year { Text(year).font(.caption).foregroundStyle(.secondary) }
                }
                Spacer(minLength: 8)
                if let rating {
                    HStack(spacing: 4) {
                        Image(systemName: "star.fill").foregroundStyle(Color.brand)
                        Text("\(rating)/10").font(.subheadline.weight(.bold)).monospacedDigit()
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Rated \(rating) of 10")
                } else {
                    Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                }
            }
            .padding(10)
            .background(Color(.secondarySystemBackground).opacity(0.5), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Color.primary.opacity(0.18)))
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityHint("Opens the movie")
    }
}

/// Оценка или отзыв в списке «Reviews» профиля: рамка с фильмом, ниже текст (если есть) и давность.
struct ReviewCard: View {
    let review: Review

    private var snapshot: MovieSnapshot {
        MovieSnapshot(movieID: review.movieID, title: review.movieTitle, year: review.year, posterPath: review.posterPath)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ReviewMovieFrame(movie: snapshot, rating: review.rating)
            if !review.text.isEmpty {
                Text(review.text).font(.body).fixedSize(horizontal: false, vertical: true)
            }
            Text(PostRules.ageText(of: review.updatedAt)).font(.caption).foregroundStyle(.secondary)
        }
        .padding(.horizontal, 16).padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Раздел Reviews профиля: все оценки и отзывы человека.
struct ProfileReviewsSection: View {
    let reviews: [Review]
    let isMe: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if reviews.isEmpty {
                Text(isMe ? "Rate a movie on its page and your rating will appear here." : "No reviews yet.")
                    .font(.subheadline).foregroundStyle(.secondary).padding(.horizontal, 16)
            }
            LazyVStack(spacing: 0) {
                ForEach(reviews) { review in
                    ReviewCard(review: review)
                    Divider()
                }
            }
        }
    }
}
