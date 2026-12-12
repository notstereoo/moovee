import UIKit
import XCTest

@testable import Novistar

final class HeroTests: XCTestCase {
    private func art(_ json: String) throws -> HeroArt {
        try JSONDecoder().decode(HeroDTO.self, from: Data(json.utf8)).art
    }

    func testPicksTextlessBackdropEnglishLogoAndOfficialTrailer() throws {
        let art = try art(
            """
            {"genres":[{"name":"Action"}],
             "images":{
               "backdrops":[
                 {"file_path":"/titled.jpg","width":3840,"iso_639_1":"en","vote_average":9,"vote_count":9},
                 {"file_path":"/small.jpg","width":1280,"iso_639_1":null,"vote_average":8,"vote_count":5},
                 {"file_path":"/clean.jpg","width":1920,"iso_639_1":null,"vote_average":5,"vote_count":2}],
               "logos":[
                 {"file_path":"/vector.svg","width":500,"iso_639_1":"en","vote_average":9,"vote_count":1},
                 {"file_path":"/logo.png","width":500,"iso_639_1":"en","vote_average":3,"vote_count":1}]},
             "videos":{"results":[
               {"key":"fan","name":"Fan","type":"Trailer","site":"YouTube","official":false,"iso_639_1":"en"},
               {"key":"real","name":"Real","type":"Trailer","site":"YouTube","official":true,"iso_639_1":"en"}]}}
            """)
        XCTAssertEqual(art.backdropPath, "/clean.jpg")
        XCTAssertEqual(art.logoPath, "/logo.png")
        XCTAssertEqual(art.trailerKey, "real")
        XCTAssertEqual(art.genres, ["Action"])
    }

    func testNoCleanBackdropOrTrailer() throws {
        let art = try art(
            #"{"images":{"backdrops":[{"file_path":"/titled.jpg","width":3840,"iso_639_1":"en"}]},"videos":{"results":[]}}"#)
        XCTAssertNil(art.backdropPath)
        XCTAssertNil(art.trailerKey)
    }
}

final class SystemCollectionDuplicateTests: XCTestCase {
    func testKeepsTheFullestListOfEachKind() {
        let later = UUID(), emptyLater = UUID(), watched = UUID(), emptyWatched = UUID(), ordinary = UUID()
        let duplicates = RemoteDirectory.duplicateSystemIDs([
            (emptyLater, true, false, 0), (later, true, false, 9), (watched, false, true, 10),
            (emptyWatched, false, true, 0), (ordinary, false, false, 3),
        ])
        XCTAssertEqual(duplicates, [emptyLater, emptyWatched])
    }
}

final class DarkLogoTests: XCTestCase {
    private func image(_ color: UIColor) -> CGImage {
        let size = CGSize(width: 64, height: 32)
        return UIGraphicsImageRenderer(size: size).image { context in
            color.setFill()
            context.fill(CGRect(origin: .zero, size: size))
        }.cgImage!
    }

    func testOnlyNearBlackLogosAreRejected() {
        XCTAssertTrue(HeroImages.isTooDark(image(.black)))
        XCTAssertTrue(HeroImages.isTooDark(image(UIColor(white: 0.15, alpha: 1))))
        XCTAssertFalse(HeroImages.isTooDark(image(UIColor(red: 0.55, green: 0, blue: 0, alpha: 1))))
        XCTAssertFalse(HeroImages.isTooDark(image(.white)))
    }
}
