@testable import App
import Fluent
import XCTVapor

final class PlacesTests: AppTestCase {
    override func setUp() async throws {
        try await super.setUp()
        try await SeedData.seed(on: app.db, includeDemoUsers: false, passwords: app.password.async)
    }

    func testPaginationWalksAllPagesWithoutDuplicates() async throws {
        for index in 0..<4 {
            let place = SeedData.places()[0]
            place.id = nil
            place.slug = "extra-\(index)"
            place.name = "Extra \(index)"
            try await place.create(on: app.db)
        }

        var seen: [String] = []
        var cursor: String?
        var pages = 0
        repeat {
            let path = "v1/places?limit=2" + (cursor.map { "&cursor=\($0)" } ?? "")
            let page = try await get(App.Page<PlaceDTO>.self, path)
            XCTAssertLessThanOrEqual(page.items.count, 2)
            seen += page.items.map(\.id)
            cursor = page.nextCursor
            pages += 1
        } while cursor != nil && pages < 10

        XCTAssertEqual(pages, 4)
        XCTAssertEqual(seen.count, 7)
        XCTAssertEqual(Set(seen).count, 7)
        XCTAssertEqual(seen.first, seen.first?.lowercased())
    }

    func testFullTextSearchAndCategoryFilter() async throws {
        let rose = try await get(App.Page<PlaceDTO>.self, "v1/places?q=rose")
        XCTAssertEqual(rose.items.map(\.name), ["Petra"])

        let prefix = try await get(App.Page<PlaceDTO>.self, "v1/places?q=Floatin")
        XCTAssertEqual(prefix.items.map(\.name), ["Dead Sea"])

        let gateway = try await get(App.Page<PlaceDTO>.self, "v1/places?q=gateway%20petra")
        XCTAssertEqual(gateway.items.map(\.name), ["The Siq"])

        let natural = try await get(App.Page<PlaceDTO>.self, "v1/places?category=natural")
        XCTAssertEqual(natural.items.map(\.name), ["Dead Sea"])

        let none = try await get(App.Page<PlaceDTO>.self, "v1/places?q=%27%3B%20drop%20table")
        XCTAssertTrue(none.items.isEmpty)
        XCTAssertNil(none.nextCursor)
    }

    func testInvalidCursorAndCategoryAreBadRequests() async throws {
        try await app.test(.GET, "v1/places?cursor=%%%", afterResponse: { res async in
            self.assertError(res, .badRequest, "bad_request")
        })
        try await app.test(.GET, "v1/places?category=nightlife", afterResponse: { res async in
            self.assertError(res, .badRequest, "bad_request")
        })
    }

    func testTrendingOrdersByRatingTimesReviews() async throws {
        let trending = try await get([PlaceDTO].self, "v1/places/trending")
        XCTAssertEqual(trending.map(\.name), ["Petra", "Dead Sea", "The Siq"])
        let top = try await get([PlaceDTO].self, "v1/places/trending?limit=1")
        XCTAssertEqual(top.count, 1)
    }

    func testPlaceDetailAndARExperience() async throws {
        let petraID = "7782cc42-6029-4891-99a4-ae9b14eebc34"
        let petra = try await get(PlaceDTO.self, "v1/places/\(petraID)")
        XCTAssertEqual(petra.images, ["petra5", "gate_for_petra", "petra6"])
        XCTAssertEqual(petra.openingHours.friday.openTime, "06:00")

        try await app.test(.GET, "v1/places/\(petraID)/ar-experience", afterResponse: { res async throws in
            XCTAssertEqual(res.status, .ok)
            let json = try JSONSerialization.jsonObject(with: Data(res.body.readableBytesView)) as? [String: Any]
            let source = try XCTUnwrap(json?["modelSource"] as? [String: Any])
            XCTAssertEqual(source["type"] as? String, "placeholder")
            XCTAssertNil(source["fileName"], "nil fields are omitted")
            XCTAssertNil(source["url"])
            let experience = try res.content.decode(ARExperienceDTO.self)
            XCTAssertEqual(experience.placeId, petraID)
            XCTAssertEqual(experience.title, "Al-Khazneh")
            XCTAssertEqual(experience.modelSource, .placeholder)
        })

        try await app.test(.GET, "v1/places/76211455-2af2-49f2-9746-a182d3b15831/ar-experience", afterResponse: { res async in
            self.assertError(res, .notFound, "not_found")
        })
        try await app.test(.GET, "v1/places/not-a-uuid", afterResponse: { res async in
            self.assertError(res, .notFound, "not_found")
        })
    }

    func testARModelSourceFlatEncodingRoundTrips() throws {
        for source in [ARModelSourceDTO.bundled(fileName: "Treasury"), .remote(url: "https://cdn.dalil.app/t.usdz"), .placeholder] {
            let data = try JSONEncoder().encode(source)
            XCTAssertEqual(try JSONDecoder().decode(ARModelSourceDTO.self, from: data), source)
        }
        let bundled = String(decoding: try JSONEncoder().encode(ARModelSourceDTO.bundled(fileName: "T")), as: UTF8.self)
        XCTAssertTrue(bundled.contains(#""type":"bundled""#) && bundled.contains(#""fileName":"T""#), bundled)
    }

    func testAchievementsArePublic() async throws {
        let achievements = try await get([AchievementDTO].self, "v1/achievements")
        XCTAssertEqual(achievements.count, 12)
    }

    private func get<T: Decodable>(_ type: T.Type, _ path: String) async throws -> T {
        var value: T?
        try await app.test(.GET, path, afterResponse: { res async throws in
            XCTAssertEqual(res.status, .ok, res.body.string)
            value = try res.content.decode(T.self)
        })
        return try XCTUnwrap(value)
    }
}
