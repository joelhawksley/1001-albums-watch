import Foundation
import Testing
@testable import AlbumsCore

struct AlbumsCoreTests {
    private func fixture() throws -> Data {
        try Data(contentsOf: #require(Bundle.module.url(forResource: "project", withExtension: "json", subdirectory: "Fixtures")))
    }

    @Test(arguments: [
        " sample-project ", "/sample-project/", "https://1001albumsgenerator.com/sample-project/",
        "1001albumsgenerator.com/sample-project", "https://1001albumsgenerator.com/Sample-Project?x=1",
        "\tsample-project\n", "sample-project?ref=home", "http://www.1001albumsgenerator.com/sample-project#top",
        "WWW.1001albumsgenerator.com/sample-project", "https://1001albumsgenerator.com/sample-project/history",
        "sample-project/history"
    ])
    func acceptsProjectAddresses(_ input: String) throws {
        #expect(try ProjectName(input).value == "sample-project")
    }

    @Test(arguments: [
        "", "example.org/project", "https://example.org/project", "https://1001albumsgenerator.com.evil.example/project",
        "https://1001albumsgenerator.com", "https://1001albumsgenerator.com/api/v1/projects/x", "my project",
        "https://1001albumsgenerator.com/a%2Fb", "https://name@1001albumsgenerator.com/project",
        "/shares", "https://1001albumsgenerator.com/shares/not-a-share-id", "shares/685d83826298a765872741bb/latest",
        "1001albumsgenerator.com/albums", "https://1001albumsgenerator.com/albums/2m8DWhADf8ui1MDNAmjX8I"
    ])
    func rejectsNonProjectAddresses(_ input: String) {
        #expect(throws: AlbumsError.invalidAddress) { try ProjectName(input) }
        #expect(!ProjectName.isShareAddress(input))
    }

    @Test(arguments: [
        "https://1001albumsgenerator.com/shares/685d83826298a765872741bb",
        "1001albumsgenerator.com/shares/685d83826298a765872741bb/2026",
        " /shares/685d83826298a765872741bb ",
        "https://1001albumsgenerator.com/albums/2m8DWhADf8ui1MDNAmjX8I/surrealistic-pillow?utm_source=twitter"
    ])
    func detectsShareAddresses(_ input: String) {
        #expect(throws: AlbumsError.shareAddress) { try ProjectName(input) }
        #expect(ProjectName.isShareAddress(input))
    }

    @Test func decodesHistoryAndCountsOnlyStarRatings() throws {
        var project = try JSONDecoder().decode(Project.self, from: fixture())
        let previous = try #require(project.previousAlbum)
        #expect(project.paused == true)
        #expect(previous.album.name == "Odelay")
        #expect(project.ratedCount == 1)
        #expect(project.history[1].rating == nil)
        #expect(previous.rating == nil)
        project.markRated(previous, value: 4, notes: "Great")
        let cached = try JSONDecoder().decode(Project.self, from: JSONEncoder().encode(project))
        #expect(cached.ratedCount == 2)
        #expect(cached.previousAlbum?.id == previous.id)
        #expect(cached.previousAlbum?.rating == 4)
        #expect(cached.previousAlbum?.review == "Great")
    }

    @Test func buildsRatingRequestWithBothIdentifiers() throws {
        let project = try JSONDecoder().decode(Project.self, from: fixture())
        let entry = try #require(project.previousAlbum)
        let name = try ProjectName("sample-project")
        let request = try AlbumsAPI.previousAlbumRatingRequest(project: name, entry: entry, rating: 5, notes: "Loved it")
        #expect(request.url?.absoluteString == "https://1001albumsgenerator.com/api/sample-project/5f34ee8bf0857e55ed5ebfa4/rate")
        #expect(request.httpMethod == "POST")
        #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/json")
        let payload = try #require(request.httpBody)
        let body = try #require(JSONSerialization.jsonObject(with: payload) as? [String: Any])
        #expect(body["generatedAlbumId"] as? String == "6ae2c86dba337b633d982a15")
        #expect(body["rating"] as? Int == 5)
        #expect(body["notes"] as? String == "Loved it")
        #expect(body["fromHistoryView"] as? Bool == false)
        #expect(body["isUserAlbum"] as? Bool == false)
        #expect(throws: AlbumsError.invalidRating) {
            try AlbumsAPI.previousAlbumRatingRequest(project: name, entry: entry, rating: 0, notes: "")
        }
    }

    @Test func previousAlbumUsesGenerationTimeRatherThanHistoryOrder() throws {
        var json = try #require(JSONSerialization.jsonObject(with: fixture()) as? [String: Any])
        let history = try #require(json["history"] as? [[String: Any]])
        json["history"] = Array(history.reversed())
        let decoder = JSONDecoder()
        let reversed = try decoder.decode(Project.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(reversed.previousAlbum?.id == "6ae2c86dba337b633d982a15")

        json["history"] = []
        let noHistory = try decoder.decode(Project.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(noHistory.previousAlbum == nil)
    }

    @Test func decodesProjectWithoutPauseState() throws {
        var json = try #require(JSONSerialization.jsonObject(with: fixture()) as? [String: Any])
        json.removeValue(forKey: "paused")
        let project = try JSONDecoder().decode(Project.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(project.paused == nil)
        #expect(project.previousAlbum?.album.name == "Odelay")
        let cached = try JSONDecoder().decode(Project.self, from: JSONEncoder().encode(project))
        #expect(cached.paused == nil)
    }
}
