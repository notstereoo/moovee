import SwiftUI

/// Опросник о вкусах. Показывается один раз после первого входа; потом доступен из настроек.
struct OnboardingView: View {
    let editing: Bool
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ViewModelHost(make: { $0.makeOnboardingViewModel(editing: editing) }) { model in
            OnboardingContent(model: model)
                .onChange(of: model.phase) { _, phase in
                    if phase == .finished { dismiss() }
                }
        }
        // Обложка лежит поверх таб-бара: подсказки показываем и здесь.
        .overlay(alignment: .bottom) { ToastHost(bottom: 120) }
        .interactiveDismissDisabled()
    }
}

private struct OnboardingContent: View {
    @Bindable var model: OnboardingViewModel
    @Environment(\.dismiss) private var dismiss

    private let columns = [GridItem(.adaptive(minimum: 100), spacing: 12, alignment: .top)]

    var body: some View {
        NavigationStack {
            content
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        if model.step == .actors {
                            Button("Back", systemImage: "chevron.left") { Task { await model.back() } }
                        } else if model.editing {
                            Button("Cancel") { dismiss() }
                        }
                    }
                    ToolbarItem(placement: .principal) {
                        Text("\(model.step.rawValue + 1) of 2").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        if !model.editing {
                            Button("Skip all") { Task { await model.skipAll() } }
                        }
                    }
                }
        }
        .tint(Color.primary)
        .task { await model.start() }
    }

    @ViewBuilder
    private var content: some View {
        switch model.phase {
        case .loading:
            ProgressView().controlSize(.large)
        case .failed(let message):
            VStack(spacing: 12) {
                ErrorStateView(message: message) { Task { await model.start() } }
                Button("Close") { dismiss() }
            }
        case .ready, .saving, .finished:
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    header
                    searchField
                    if model.step == .movies { movieGrid } else { actorGrid }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
            .id(model.step)
            .scrollDismissesKeyboard(.immediately)
            .safeAreaInset(edge: .bottom) { footer }
            .task(id: model.query) {
                // Пустой запрос уже загружен при открытии шага.
                try? await Task.sleep(for: .milliseconds(300))
                guard !Task.isCancelled else { return }
                await model.search()
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(model.step == .movies ? "Pick movies you love" : "Pick actors you love")
                .font(.title.bold())
                .fixedSize(horizontal: false, vertical: true)
            Text("Up to \(OnboardingViewModel.limit). It shapes your recommendations — and it's optional.")
                .font(.subheadline).foregroundStyle(.secondary)
        }
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField(model.step == .movies ? "Search movies" : "Search actors", text: $model.query)
                .autocorrectionDisabled()
            if model.isSearching {
                ProgressView()
            } else if !model.query.isEmpty {
                Button("Clear", systemImage: "xmark.circle.fill") { model.query = "" }
                    .labelStyle(.iconOnly).foregroundStyle(.secondary)
            }
        }
        .padding(12)
        .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    // MARK: Фильмы

    private var movieGrid: some View {
        LazyVGrid(columns: columns, spacing: 16) {
            ForEach(model.movieResults) { movie in
                let selected = model.isSelected(movie: movie)
                Button { model.toggle(movie) } label: {
                    VStack(alignment: .leading, spacing: 5) {
                        PosterImage(path: movie.posterPath, title: movie.title, size: .w342)
                            .overlay { selectionFrame(selected, shape: RoundedRectangle(cornerRadius: 12, style: .continuous)) }
                        Text(movie.title).font(.caption.weight(.semibold)).lineLimit(2, reservesSpace: true)
                        Text(movie.year ?? "").font(.caption2).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }

    // MARK: Актёры

    private var actorGrid: some View {
        LazyVGrid(columns: columns, spacing: 18) {
            ForEach(model.actorResults) { person in
                let selected = model.isSelected(actor: person.id)
                Button { model.toggle(person.ref) } label: {
                    VStack(spacing: 6) {
                        PersonAvatar(path: person.profilePath, name: person.name, size: 92)
                            .overlay { selectionFrame(selected, shape: Circle()) }
                        Text(person.name).font(.caption.weight(.semibold)).lineLimit(2, reservesSpace: true)
                        Text(person.knownForText).font(.caption2).foregroundStyle(.secondary).lineLimit(2, reservesSpace: true)
                    }
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }

    private func selectionFrame(_ selected: Bool, shape: some InsettableShape) -> some View {
        ZStack(alignment: .topTrailing) {
            shape.strokeBorder(Color.brand, lineWidth: 3)
            Image(systemName: "checkmark.circle.fill")
                .font(.title2)
                .foregroundStyle(.white, Color.brand)
                .padding(4)
        }
        .opacity(selected ? 1 : 0)
    }

    // MARK: Низ

    private var footer: some View {
        VStack(spacing: 10) {
            if model.selectedCount > 0 { selectionStrip }
            Button {
                Task { await model.next() }
            } label: {
                Group {
                    if model.phase == .saving {
                        ProgressView()
                    } else if model.step == .movies {
                        Text("Continue")
                    } else {
                        Text(model.editing ? "Save" : "Done")
                    }
                }
                .font(.headline)
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.primary)
            .controlSize(.large)
            .disabled(model.phase == .saving)
            Button("Skip this step") { Task { await model.skipStep() } }
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .disabled(model.phase == .saving)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial)
    }

    /// Выбранное: видно всегда (даже если уже ищем другое), нажатие убирает.
    private var selectionStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                if model.step == .movies {
                    ForEach(model.movies) { movie in
                        removable(movie.title) {
                            PosterImage(path: movie.posterPath, title: movie.title, size: .w185).frame(width: 40, height: 60)
                        } action: {
                            model.toggle(movie)
                        }
                    }
                } else {
                    ForEach(model.actors) { person in
                        removable(person.name) {
                            PersonAvatar(path: person.profilePath, name: person.name, size: 48)
                        } action: {
                            model.toggle(person)
                        }
                    }
                }
                Text("\(model.selectedCount)/\(OnboardingViewModel.limit)")
                    .font(.footnote.monospacedDigit()).foregroundStyle(.secondary)
            }
            .padding(.top, 6)
        }
    }

    private func removable(_ name: String, @ViewBuilder image: () -> some View, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            image()
                .overlay(alignment: .topTrailing) {
                    Image(systemName: "xmark.circle.fill").font(.footnote)
                        .foregroundStyle(.white, .black.opacity(0.6))
                        .offset(x: 4, y: -4)
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Remove \(name)")
    }
}
