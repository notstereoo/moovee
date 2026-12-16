import SwiftData
import SwiftUI

/// Сохранение фильма из любого места приложения: «+» сразу кладёт в «Saved», долгое нажатие или «Change»
/// в подсказке открывает выбор подборок. Окно показывается поверх того, что сейчас на экране
/// (в том числе поверх других окон), поэтому экранам не нужен собственный `.sheet`.
@MainActor @Observable
final class SaveFlow {
    static let shared = SaveFlow()
    private(set) var isPresenting = false
    @ObservationIgnored private var dependencies: AppDependencies?
    @ObservationIgnored private var container: ModelContainer?

    func configure(_ dependencies: AppDependencies, container: ModelContainer) {
        self.dependencies = dependencies
        self.container = container
    }

    /// `scheme` — тема экрана, с которого сохраняют: Home и страница фильма тёмные и при светлой теме телефона.
    func quickSave(_ movie: Movie, scheme: ColorScheme) {
        guard let dependencies, let me = dependencies.session.currentUser else { return }
        do {
            try dependencies.collections.add(movie, to: dependencies.collections.watchLater(of: me), as: me)
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            showSaved(movie, message: String(localized: "Added to Saved"), scheme: scheme)
        } catch {
            ToastCenter.shared.show(userMessage(for: error))
        }
    }

    /// Подсказка о сохранении с кнопкой «Change».
    func showSaved(_ movie: Movie, message: String, scheme: ColorScheme = .dark) {
        ToastCenter.shared.show(message, actionTitle: String(localized: "Change")) { [weak self] in
            self?.openCollections(for: movie, scheme: scheme)
        }
    }

    func openCollections(for movie: Movie, scheme: ColorScheme = .dark) {
        guard !isPresenting, let dependencies, let container,
            var top = UIApplication.shared.connectedScenes
                .compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first?.rootViewController
        else { return }
        while let next = top.presentedViewController, !next.isBeingDismissed { top = next }
        ToastCenter.shared.dismiss()
        let sheet = SaveToCollectionSheet(movie: movie)
            .onDisappear { SaveFlow.shared.isPresenting = false }
            .environment(dependencies)
            .environment(dependencies.session)
            .environment(\.catalog, dependencies.catalog)
            .modelContainer(container)
        let host = UIHostingController(rootView: sheet)
        host.overrideUserInterfaceStyle = scheme == .dark ? .dark : .light
        host.sheetPresentationController?.detents = [.large()]
        top.present(host, animated: true)
        isPresenting = host.presentingViewController != nil
    }
}

/// Выбор одной или нескольких собственных подборок для фильма.
struct SaveToCollectionSheet: View {
    let movie: Movie

    var body: some View {
        ViewModelHost(make: { $0.makeSaveViewModel(movie: movie) }) { SaveToCollectionContent(model: $0) }
    }
}

private struct SaveToCollectionContent: View {
    @Bindable var model: SaveToCollectionViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var showNew = false
    @State private var confirmUnsave: MovieCollection?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    // «Saved» и «Watched» закреплены отдельными кнопками над своими подборками.
                    if let saved = model.watchLater { savedButton(saved) }
                    if let watched = model.watched { savedButton(watched).padding(.top, 8) }
                    Text("Collections")
                        .font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                        .padding(.top, 18).padding(.bottom, 4).padding(.horizontal, 10)
                        .accessibilityAddTraits(.isHeader)
                    ForEach(model.mine) { row($0) }
                    createRow
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
            }
            .navigationTitle("Save to collection")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .sheet(isPresented: $showNew) {
                CollectionEditorView(onSaved: {
                    model.addToNew($0)
                    finish(String(localized: "Saved to \($0.title)"), added: true)
                })
            }
            .errorAlert($model.errorMessage)
            .confirmationDialog(
                "Remove from Saved?", isPresented: Binding(get: { confirmUnsave != nil }, set: { if !$0 { confirmUnsave = nil } }),
                titleVisibility: .visible, presenting: confirmUnsave
            ) { saved in
                Button("Remove", role: .destructive) { apply(saved) }
                Button("Cancel", role: .cancel) {}
            } message: { _ in
                Text("The movie will also be removed from your collections.")
            }
        }
        .presentationDetents([.large])
    }

    private func savedButton(_ c: MovieCollection) -> some View {
        choiceButton(c)
            .padding(10)
            .background(Color.primary.opacity(0.09), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private func row(_ c: MovieCollection) -> some View {
        choiceButton(c).padding(.horizontal, 10).padding(.vertical, 6)
    }

    private func choiceButton(_ c: MovieCollection) -> some View {
        let added = model.contains(c)
        return Button {
            choose(c)
        } label: {
            HStack(spacing: 12) {
                CollectionRowLabel(collection: c)
                // Отмечено — та же инверсия, что и у кнопки «+»: без цвета акцента.
                Image(systemName: added ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .symbolRenderingMode(added ? .palette : .monochrome)
                    .foregroundStyle(added ? Color(.systemBackground) : .secondary, Color.primary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(added ? "Added" : "Not added")
    }

    private var createRow: some View {
        Button {
            showNew = true
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "plus")
                    .font(.title3.weight(.semibold))
                    .frame(width: 44, height: 44)
                    .background(Color.primary.opacity(0.1), in: CollectionRowLabel.coverShape)
                    .accessibilityHidden(true)
                Text("Create collection").font(.body.weight(.medium))
                Spacer()
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 10).padding(.vertical, 6)
    }

    /// Выбор подборки: отклик и отметка в строке. Окно не закрывается само — только «Done» или свайп вниз.
    private func choose(_ c: MovieCollection) {
        if c.isWatchLater, model.contains(c), model.mine.contains(where: model.contains) {
            confirmUnsave = c
        } else {
            apply(c)
        }
    }

    private func apply(_ c: MovieCollection) {
        guard let added = model.toggle(c) else { return }
        let name = c.displayTitle
        finish(
            added
                ? (c.isWatchLater ? String(localized: "Added to Saved") : String(localized: "Saved to \(name)"))
                : String(localized: "Removed from \(name)"),
            added: added)
    }

    private func finish(_ message: String, added: Bool) {
        if added {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        } else {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
        ToastCenter.shared.show(message)
    }
}
