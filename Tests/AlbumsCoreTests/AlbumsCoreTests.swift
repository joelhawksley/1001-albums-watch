import Foundation
import Testing
@testable import AlbumsCore

struct AlbumsCoreTests {
    private func fixture() throws -> Data {
        try Data(contentsOf: #require(Bundle.module.url(forResource: "project", withExtension: "json", subdirectory: "Fixtures")))
    }

    @Test(arguments: [
        " sample-project ", "https://1001albumsgenerator.com/sample-project/",
        "1001albumsgenerator.com/sample-project", "https://1001albumsgenerator.com/Sample-Project?x=1"
    ])
    func acceptsProjectAddresses(_ input: String) throws {
        #expect(try ProjectName(input).value == "sample-project")
    }

    @Test(arguments: [
        "", "https://example.org/project", "https://1001albumsgenerator.com.evil.example/project",
        "https://1001albumsgenerator.com/shares/id", "https://1001albumsgenerator.com/project/history",
        "https://1001albumsgenerator.com/a%2Fb", "https://name@1001albumsgenerator.com/project"
    ])
    func rejectsNonProjectAddresses(_ input: String) {
        #expect(throws: AlbumsError.invalidAddress) { try ProjectName(input) }
    }

    @Test func decodesHistoryAndCountsOnlyStarRatings() throws {
        var project = try JSONDecoder().decode(Project.self, from: fixture())
        let current = try #require(project.currentAlbum)
        #expect(project.paused)
        #expect(current.name == "Ray Of Light")
        #expect(current.artwork(width: 210)?.lastPathComponent == "medium.png")
        #expect(project.newestFirst.map(\.id) == project.history.reversed().map(\.id))
        #expect(project.ratedCount == 1)
        #expect(project.history[1].rating == nil)
        #expect(project.history[2].rating == nil)
        project.markRated(project.history[2], value: 4, notes: "Great")
        let cached = try JSONDecoder().decode(Project.self, from: JSONEncoder().encode(project))
        #expect(cached.ratedCount == 2)
        #expect(cached.newestFirst.first?.review == "Great")
    }

    @Test func buildsRatingRequestWithBothIdentifiers() throws {
        let project = try JSONDecoder().decode(Project.self, from: fixture())
        let entry = project.history[1]
        let name = try ProjectName("sample-project")
        let request = try AlbumsAPI.ratingRequest(project: name, entry: entry, rating: 5, notes: "Loved it")
        #expect(request.url?.absoluteString == "https://1001albumsgenerator.com/api/sample-project/5f34ee8bf0857e55ed5eba11/rate")
        #expect(request.httpMethod == "POST")
        #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/json")
        let payload = try #require(request.httpBody)
        let body = try #require(JSONSerialization.jsonObject(with: payload) as? [String: Any])
        #expect(body["generatedAlbumId"] as? String == "6aded3e297ce6a72c16d8651")
        #expect(body["rating"] as? Int == 5)
        #expect(body["notes"] as? String == "Loved it")
        #expect(body["fromHistoryView"] as? Bool == true)
        #expect(body["isUserAlbum"] as? Bool == false)
        #expect(throws: AlbumsError.invalidRating) {
            try AlbumsAPI.ratingRequest(project: name, entry: entry, rating: 0, notes: "")
        }
    }

    @Test func queuedRatingMatchesOnlyOneNewGenerationAfterRollover() throws {
        let data = try fixture()
        var json = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        var history = try #require(json["history"] as? [[String: Any]])
        let album = try #require(json["currentAlbum"])
        var repeatEntry: [String: Any] = [
            "album": album, "generatedAlbumId": "older", "generatedAt": "2020-08-09T01:00:00.024Z"
        ]
        history.append(repeatEntry)
        json["history"] = history
        let decoder = JSONDecoder()
        let before = try decoder.decode(Project.self, from: JSONSerialization.data(withJSONObject: json))
        let pending = PendingRating(album: try #require(before.currentAlbum), value: 4, notes: "", history: before.history)
        #expect(pending.matchingEntry(in: before) == nil)

        json.removeValue(forKey: "currentAlbum")
        let noMatch = try decoder.decode(Project.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(pending.matchingEntry(in: noMatch) == nil)
        repeatEntry["generatedAlbumId"] = "newer"
        history.append(repeatEntry)
        json["history"] = history
        let after = try decoder.decode(Project.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(pending.matchingEntry(in: after)?.id == "newer")
        repeatEntry["generatedAlbumId"] = "ambiguous"
        history.append(repeatEntry)
        json["history"] = history
        let ambiguous = try decoder.decode(Project.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(pending.matchingEntry(in: ambiguous) == nil)
    }
}
