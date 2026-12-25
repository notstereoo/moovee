import XCTest

@testable import Novistar

final class SocialProofTests: XCTestCase {
    private func person(_ name: String, _ change: (inout ProofPerson) -> Void) -> ProofPerson {
        var p = ProofPerson(id: UUID(), name: name)
        change(&p)
        return p
    }

    func testNobodyMeansNoBadge() {
        XCTAssertNil(ProofSummary([]))
    }

    func testFavoriteLeadsAndTheRestIsCounted() {
        let people = ProofPerson.ranked([
            person("Max") { $0.watched = true },
            person("Anna") { $0.favorite = true; $0.rating = 9; $0.review = "Great" },
        ])
        let summary = ProofSummary(people)
        XCTAssertEqual(summary?.title, "Anna’s favorite")
        XCTAssertEqual(summary?.detail, "2 watched · 1 review")
    }

    func testSingleRatingHasNoSecondLine() {
        let summary = ProofSummary([person("Anna") { $0.rating = 9 }])
        XCTAssertEqual(summary?.title, "Anna rated it 9")
        XCTAssertNil(summary?.detail)
    }

    func testSeveralPeopleWantToWatch() {
        let people = ["Anna", "Max", "Kim"].map { name in person(name) { $0.saved = true } }
        XCTAssertEqual(ProofSummary(people)?.title, "3 people you follow want to watch")
    }
}
