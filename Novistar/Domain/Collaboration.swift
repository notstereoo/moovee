import Foundation

extension MovieCollection {
    /// Соавторы по порядку присоединения.
    var coauthors: [UUID] { coauthorIDs.split(separator: ",").compactMap { UUID(uuidString: String($0)) } }
    /// Есть соавторы: такую подборку редактируют несколько человек.
    var isShared: Bool { !coauthorIDs.isEmpty }
    /// Локальная копия сохранённой чужой подборки.
    var isCopy: Bool { !frozenFor.isEmpty }
    /// Id подборки на сервере: у копии это id оригинала (лайки, сохранения, ссылки).
    var sourceID: UUID { UUID(uuidString: originalID) ?? id }

    func isCoauthor(_ userID: UUID) -> Bool { coauthorIDs.contains(userID.uuidString) }

    /// Менять содержимое могут владелец и соавторы. Копии только для чтения.
    func canEdit(_ userID: UUID) -> Bool { !isCopy && (owner?.id == userID || isCoauthor(userID)) }
}

/// Каким подборка была на сервере при последней сверке. Отправляется только разница с этим состоянием,
/// поэтому правки соавторов и других устройств не затираются.
struct CollectionSyncBase: Codable, Equatable {
    var title: String
    var details: String
    var isPublic: Bool
    var cover: String?
    var themeID: String
    var pin: Int
    /// id строки фильма → позиция.
    var items: [UUID: Int]
}

/// Что сделать с фильмами подборки на сервере.
struct CollectionItemsPlan: Equatable {
    struct Entry: Equatable {
        let id: UUID
        /// Один и тот же фильм не может лежать дважды.
        let title: String
        let position: Int
    }

    var delete: [UUID] = []
    var insert: [Entry] = []
    var move: [Entry] = []

    /// `base == nil` — сверки ещё не было. Тогда своя личная подборка заменяет серверную целиком,
    /// а в общей только добавляем: чужие фильмы удалять нельзя.
    static func make(local: [Entry], remote: [Entry], base: [UUID: Int]?, shared: Bool) -> CollectionItemsPlan {
        let localIDs = Set(local.map(\.id))
        let remoteByID = Dictionary(remote.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        var plan = CollectionItemsPlan()
        if let base {
            plan.delete = remote.map(\.id).filter { base[$0] != nil && !localIDs.contains($0) }
        } else if !shared {
            plan.delete = remote.map(\.id).filter { !localIDs.contains($0) }
        }
        let gone = Set(plan.delete)
        var titles = Set(remote.filter { !gone.contains($0.id) }.map(\.title))
        var next = (remote.filter { !gone.contains($0.id) }.map(\.position).max() ?? -1) + 1
        for entry in local.sorted(by: { $0.position < $1.position }) {
            if let server = remoteByID[entry.id] {
                // Переставляем только то, что переставили на этом устройстве.
                if server.position != entry.position, base.map({ $0[entry.id] != entry.position }) ?? !shared {
                    plan.move.append(entry)
                }
            } else if base?[entry.id] == nil, titles.insert(entry.title).inserted {
                // Был на сервере и пропал — значит, его удалил соавтор: не возвращаем.
                plan.insert.append(
                    shared ? Entry(id: entry.id, title: entry.title, position: next) : entry)
                next += 1
            }
        }
        return plan
    }
}

enum CollaborationRules {
    static let maxCoauthors = 10
    /// Сколько авторов показывать в шапке до кнопки «ещё».
    static let shownAuthors = 2
}
