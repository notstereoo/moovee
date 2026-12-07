import SwiftUI

/// Отдельное окно комментариев к посту: список и поле ввода внизу.
struct CommentsSheet: View {
    let post: FeedPost

    var body: some View {
        ViewModelHost(make: { $0.makeCommentsViewModel(post) }) { CommentsContent(model: $0) }
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
    }
}

private struct CommentsContent: View {
    @Bindable var model: CommentsViewModel
    @Environment(AppDependencies.self) private var dependencies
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
                        list
                    }
                }
            }
            .navigationTitle("Comments")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
            }
            .safeAreaInset(edge: .bottom) { inputBar }
            .errorAlert($model.errorMessage)
        }
        .task { await model.load() }
    }

    private var list: some View {
        List(model.comments) { comment in
            row(comment)
                .swipeActions {
                    if model.canDelete(comment) {
                        Button("Delete", systemImage: "trash", role: .destructive) {
                            Task { await model.delete(comment) }
                        }
                    }
                }
        }
        .listStyle(.plain)
        .scrollDismissesKeyboard(.interactively)
    }

    private func row(_ comment: PostComment) -> some View {
        HStack(alignment: .top, spacing: 10) {
            AvatarView(
                name: comment.authorName, imageData: dependencies.posts.author(id: comment.authorID)?.avatarData, size: 34)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(comment.authorName).font(.subheadline.weight(.semibold)).lineLimit(1)
                    Text(comment.createdAt.formatted(.relative(presentation: .numeric, unitsStyle: .abbreviated)))
                        .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Text(comment.text).font(.subheadline).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }

    private var inputBar: some View {
        HStack(alignment: .bottom, spacing: 10) {
            TextField("Add a comment", text: $model.draft, axis: .vertical)
                .lineLimit(1...5)
                .padding(.horizontal, 14).padding(.vertical, 9)
                .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            Button {
                Task { await model.send() }
            } label: {
                Image(systemName: "arrow.up.circle.fill").font(.system(size: 32))
            }
            .disabled(!model.canSend)
            .accessibilityLabel("Send comment")
        }
        .padding(.horizontal, 16).padding(.vertical, 8)
        .background(.bar)
    }
}
