import XCTest

@testable import Novistar

@MainActor
final class ModerationTests: XCTestCase {
    private let suite = "ModerationTests"
    private var defaults: UserDefaults!

    override func setUp() {
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
    }

    private actor Remote: ModerationRemote {
        var fails = false
        var reports: [(ReportTarget, ReportReason, String)] = []
        var list: [BlockedUser] = []
        struct Offline: Error {}

        func setFails(_ value: Bool) { fails = value }
        func blocked(userID: UUID) async throws -> [BlockedUser] {
            if fails { throw Offline() }
            return list
        }
        func block(_ id: UUID, userID: UUID) async throws {
            if fails { throw Offline() }
            list.append(BlockedUser(id: id, username: "bad", name: "Bad"))
        }
        func unblock(_ id: UUID, userID: UUID) async throws {
            if fails { throw Offline() }
            list.removeAll { $0.id == id }
        }
        func report(_ target: ReportTarget, reason: ReportReason, details: String, userID: UUID) async throws {
            reports.append((target, reason, details))
        }
    }

    private let other = BlockedUser(id: UUID(), username: "bad", name: "Bad")

    func testBlockSurvivesRestartAndIsPerAccount() async throws {
        let remote = Remote(), me = UUID()
        let center = ModerationCenter(remote: remote, defaults: defaults)
        await center.activate(userID: me)
        try await center.block(other)
        XCTAssertTrue(center.isBlocked(other.id))

        await remote.setFails(true)
        let restarted = ModerationCenter(remote: remote, defaults: defaults)
        await restarted.activate(userID: me)
        XCTAssertTrue(restarted.isBlocked(other.id))
        await restarted.activate(userID: UUID())
        XCTAssertFalse(restarted.isBlocked(other.id))
    }

    func testFailedRequestChangesNothing() async throws {
        let remote = Remote()
        let center = ModerationCenter(remote: remote, defaults: defaults)
        await center.activate(userID: UUID())
        await remote.setFails(true)
        do {
            try await center.block(other)
            XCTFail("block must throw")
        } catch {}
        XCTAssertFalse(center.isBlocked(other.id))
    }

    func testUnblockAndReportDetailsAreTrimmed() async throws {
        let remote = Remote()
        let center = ModerationCenter(remote: remote, defaults: defaults)
        await center.activate(userID: UUID())
        try await center.block(other)
        try await center.unblock(other.id)
        XCTAssertFalse(center.isBlocked(other.id))

        let target = ReportTarget(kind: .review, id: UUID())
        try await center.report(target, reason: .spam, details: "  " + String(repeating: "a", count: 600))
        let sent = await remote.reports
        XCTAssertEqual(sent.first?.0, target)
        XCTAssertEqual(sent.first?.2.count, ReportRules.maxDetails)
    }
}
