import Foundation

@MainActor @Observable
final class PersonViewModel {
    enum Phase: Equatable { case loading, loaded, failed(String) }

    let ref: PersonRef
    private(set) var person: Person?
    private(set) var phase: Phase = .loading
    private let catalog: any MovieCatalog

    init(ref: PersonRef, catalog: any MovieCatalog) {
        self.ref = ref
        self.catalog = catalog
    }

    func load() async {
        guard person == nil else { return }
        phase = .loading
        do {
            person = try await catalog.person(id: ref.id)
            phase = .loaded
        } catch is CancellationError {
            return
        } catch {
            phase = .failed(userMessage(for: error))
        }
    }
}
