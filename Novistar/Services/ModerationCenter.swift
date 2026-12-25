import Foundation
import Observation
import Supabase

/// Заблокированный пользователь: имя храним, чтобы список открывался без сети.
struct BlockedUser: Identifiable, Hashable, Codable, Sendable {
    let id: UUID
    var username: String
    var name: String
}

/// На что жалуются. `kind` совпадает с `reports.target_type`.
struct ReportTarget: Identifiable, Hashable, Sendable {
    enum Kind: String, Sendable { case profile, review, comment, collection }
    let kind: Kind
    let id: UUID
}

/// Совпадает с `reports.reason`.
enum ReportReason: String, CaseIterable, Identifiable, Sendable {
    case spam, abuse, spoiler, inappropriate, other

    var id: String { rawValue }

    var title: String {
        switch self {
        case .spam: String(localized: "Spam")
        case .abuse: String(localized: "Harassment or abuse")
        case .spoiler: String(localized: "Spoiler")
        case .inappropriate: String(localized: "Inappropriate content")
        case .other: String(localized: "Something else")
        }
    }
}

enum ReportRules {
    /// Ограничение колонки `reports.details`.
    static let maxDetails = 500
}

protocol ModerationRemote: Sendable {
    func blocked(userID: UUID) async throws -> [BlockedUser]
    func block(_ id: UUID, userID: UUID) async throws
    func unblock(_ id: UUID, userID: UUID) async throws
    func report(_ target: ReportTarget, reason: ReportReason, details: String, userID: UUID) async throws
}

/// Блокировки и жалобы вошедшего пользователя. Источник правды — сервер, на устройстве копия списка,
/// чтобы скрывать заблокированных и без сети. Локальные данные не удаляются: разблокировка всё возвращает.
@MainActor @Observable
final class ModerationCenter {
    private(set) var blocked: [BlockedUser] = []

    @ObservationIgnored private let remote: (any ModerationRemote)?
    @ObservationIgnored private let defaults: UserDefaults
    private var userID: UUID?

    init(remote: (any ModerationRemote)?, defaults: UserDefaults = .standard) {
        self.remote = remote
        self.defaults = defaults
    }

    /// Без сервера жалобу некому получить.
    var canReport: Bool { remote != nil }

    func isBlocked(_ id: UUID?) -> Bool {
        guard let id else { return false }
        return blocked.contains { $0.id == id }
    }

    private func key(_ user: UUID) -> String { "moderation.blocked.\(user.uuidString)" }

    private func store() {
        guard let userID else { return }
        defaults.set(try? JSONEncoder().encode(blocked), forKey: key(userID))
    }

    func activate(userID id: UUID?) async {
        if userID != id {
            userID = id
            blocked = id.flatMap { defaults.data(forKey: key($0)) }
                .flatMap { try? JSONDecoder().decode([BlockedUser].self, from: $0) } ?? []
        }
        guard let id, let remote else { return }
        if let fresh = try? await remote.blocked(userID: id), userID == id {
            blocked = fresh
            store()
        }
    }

    func block(_ user: BlockedUser) async throws {
        guard let userID, user.id != userID else { return }
        try await remote?.block(user.id, userID: userID)
        guard self.userID == userID, !isBlocked(user.id) else { return }
        blocked.insert(user, at: 0)
        store()
    }

    func unblock(_ id: UUID) async throws {
        guard let userID else { return }
        try await remote?.unblock(id, userID: userID)
        guard self.userID == userID else { return }
        blocked.removeAll { $0.id == id }
        store()
    }

    func report(_ target: ReportTarget, reason: ReportReason, details: String) async throws {
        guard let userID, let remote else { return }
        let text = String(details.trimmingCharacters(in: .whitespacesAndNewlines).prefix(ReportRules.maxDetails))
        try await remote.report(target, reason: reason, details: text, userID: userID)
    }
}

struct CloudModerationRemote: ModerationRemote {
    let client: SupabaseClient

    private struct Row: Decodable {
        struct Profile: Decodable {
            let username: String
            let displayName: String
            enum CodingKeys: String, CodingKey { case username, displayName = "display_name" }
        }
        let blockedID: UUID
        let profile: Profile
        enum CodingKeys: String, CodingKey { case blockedID = "blocked_id", profile = "profiles" }
    }

    private struct BlockRow: Encodable {
        let blockerID: UUID
        let blockedID: UUID
        enum CodingKeys: String, CodingKey { case blockerID = "blocker_id", blockedID = "blocked_id" }
    }

    private struct ReportRow: Encodable {
        let reporterID: UUID
        let targetType: String
        let targetID: UUID
        let reason: String
        let details: String
        enum CodingKeys: String, CodingKey {
            case reason, details
            case reporterID = "reporter_id", targetType = "target_type", targetID = "target_id"
        }
    }

    func blocked(userID: UUID) async throws -> [BlockedUser] {
        let rows: [Row] = try await client.from("blocks")
            .select("blocked_id, profiles!blocks_blocked_id_fkey(username, display_name)")
            .eq("blocker_id", value: userID).order("created_at", ascending: false).execute().value
        return rows.map {
            BlockedUser(
                id: $0.blockedID, username: $0.profile.username,
                name: $0.profile.displayName.isEmpty ? $0.profile.username : $0.profile.displayName)
        }
    }

    func block(_ id: UUID, userID: UUID) async throws {
        try await client.from("blocks")
            .upsert(BlockRow(blockerID: userID, blockedID: id), onConflict: "blocker_id,blocked_id", ignoreDuplicates: true)
            .execute()
    }

    func unblock(_ id: UUID, userID: UUID) async throws {
        try await client.from("blocks").delete().eq("blocker_id", value: userID).eq("blocked_id", value: id).execute()
    }

    func report(_ target: ReportTarget, reason: ReportReason, details: String, userID: UUID) async throws {
        try await client.from("reports").insert(
            ReportRow(
                reporterID: userID, targetType: target.kind.rawValue, targetID: target.id, reason: reason.rawValue,
                details: details)
        ).execute()
    }
}
