import SwiftUI

/// Выбор актёра для фильтров: поиск и список с аватарками; пока запрос пуст — популярные актёры.
struct ActorPickerSheet: View {
    var selectedID: Int?
    var onPick: (PersonSummary) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(AppDependencies.self) private var dependencies
    @State private var query = ""
    @State private var results: [PersonSummary] = []
    @State private var loading = true
    @State private var failure: String?
    @State private var retry = 0

    private var trimmed: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Group {
                if let failure, results.isEmpty {
                    ErrorStateView(message: failure) { retry += 1 }
                } else if loading, results.isEmpty {
                    ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if results.isEmpty {
                    ContentUnavailableView.search(text: trimmed)
                } else {
                    List(results) { person in
                        Button {
                            onPick(person)
                            dismiss()
                        } label: { row(person) }
                        .buttonStyle(.plain)
                    }
                    .listStyle(.plain)
                    .scrollDismissesKeyboard(.immediately)
                }
            }
            .navigationTitle("Add actor")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search actors…")
            .autocorrectionDisabled()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
            .task(id: "\(trimmed)|\(retry)") { await load(trimmed) }
        }
    }

    private func row(_ person: PersonSummary) -> some View {
        HStack(spacing: 14) {
            PersonAvatar(path: person.profilePath, name: person.name, size: 52)
            VStack(alignment: .leading, spacing: 3) {
                Text(person.name).font(.subheadline.weight(.semibold))
                if !person.knownForText.isEmpty {
                    Text(person.knownForText).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            Image(systemName: person.id == selectedID ? "checkmark.circle.fill" : "plus.circle")
                .font(.title2)
                .foregroundStyle(person.id == selectedID ? Color.green : .secondary)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private func load(_ text: String) async {
        failure = nil
        loading = true
        if !text.isEmpty { try? await Task.sleep(for: .milliseconds(350)) }
        guard !Task.isCancelled else { return }
        do {
            let page = text.isEmpty
                ? try await dependencies.catalog.popularPeople(page: 1)
                : try await dependencies.catalog.searchPeople(query: text, page: 1)
            guard !Task.isCancelled else { return }
            results = page.results.filter { ($0.knownForDepartment ?? "Acting") == "Acting" }
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled else { return }
            results = []
            failure = userMessage(for: error)
        }
        loading = false
    }
}
