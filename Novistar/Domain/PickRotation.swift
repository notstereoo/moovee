import Foundation

/// Ротация персональных рядов главной: название, которое несколько раз видели (или открывали) и так и не
/// сохранили, надолго уступает место следующему.
struct PickRotation: Codable, Equatable {
    struct Entry: Codable, Equatable {
        var points = 0
        var seenAt: Date?
        var openedAt: Date?
        var last: Date { max(seenAt ?? .distantPast, openedAt ?? .distantPast) }
    }

    private(set) var entries: [Int: Entry] = [:]

    /// Показы и открытия ближе этого друг к другу — один заход.
    static let visit: TimeInterval = 30 * 60
    /// Сколько очков убирают название: три захода с показом или один показ и одно открытие.
    static let limit = 3
    /// Открыть и не сохранить — отказ весомее, чем пролистать.
    static let openPoints = 2
    /// На сколько название уходит из ряда; после этого счёт начинается заново.
    static let rest: TimeInterval = 30 * 24 * 3600

    mutating func seen(_ id: Int, at now: Date) { add(id, 1, \.seenAt, now) }

    mutating func opened(_ id: Int, at now: Date) { add(id, Self.openPoints, \.openedAt, now) }

    private mutating func add(_ id: Int, _ points: Int, _ stamp: WritableKeyPath<Entry, Date?>, _ now: Date) {
        var entry = entries[id] ?? Entry()
        if now.timeIntervalSince(entry.last) >= Self.rest { entry = Entry() }
        if let previous = entry[keyPath: stamp], now.timeIntervalSince(previous) < Self.visit { return }
        entry.points += points
        entry[keyPath: stamp] = now
        entries[id] = entry
    }

    /// Убирать начинаем только со следующего захода: постеры не исчезают из-под пальца.
    func isResting(_ id: Int, at now: Date) -> Bool {
        guard let entry = entries[id], entry.points >= Self.limit else { return false }
        let age = now.timeIntervalSince(entry.last)
        return age >= Self.visit && age < Self.rest
    }

    /// Свежие названия в прежнем порядке. Отдыхающие возвращаются в хвост, только если иначе ряд вышел бы
    /// короче `minimum`: сначала те, кого не показывали дольше всех.
    func arrange<T>(_ items: [T], minimum: Int, at now: Date, id: (T) -> Int) -> [T] {
        let fresh = items.filter { !isResting(id($0), at: now) }
        guard fresh.count < minimum else { return fresh }
        let resting = items.filter { isResting(id($0), at: now) }
            .sorted { (entries[id($0)]?.last ?? now) < (entries[id($1)]?.last ?? now) }
        return fresh + resting.prefix(minimum - fresh.count)
    }

    mutating func prune(at now: Date) {
        entries = entries.filter { now.timeIntervalSince($0.value.last) < Self.rest }
    }
}
