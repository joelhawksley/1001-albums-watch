import Foundation

public enum AlbumsError: LocalizedError {
    case invalidAddress, shareAddress, projectNotFound, invalidResponse, invalidRating, ratingRejected, throttled

    public var errorDescription: String? {
        switch self {
        case .invalidAddress: "That doesn't look like a 1001 Albums project."
        case .shareAddress: "That's a share link. Use your project page address instead."
        case .projectNotFound: "Project not found. Check the URL and try again."
        case .invalidResponse: "The service returned an unexpected response."
        case .invalidRating: "Choose a rating from 1 to 5."
        case .ratingRejected: "The service didn't confirm this rating."
        case .throttled: "Please wait a moment before checking again."
        }
    }
}

public actor AlbumsAPI {
    public static let refreshInterval: TimeInterval = 21
    private var lastFetch: ContinuousClock.Instant?
    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    public func fetch(_ project: ProjectName) async throws -> Project {
        let now = ContinuousClock.now
        if let lastFetch, now - lastFetch < .seconds(Self.refreshInterval) { throw AlbumsError.throttled }
        lastFetch = now
        var request = URLRequest(url: Self.url("api", "v1", "projects", project.value))
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.timeoutInterval = 15
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw AlbumsError.invalidResponse }
        switch http.statusCode {
        case 200: return try JSONDecoder().decode(Project.self, from: data)
        case 404: throw AlbumsError.projectNotFound
        case 429: throw AlbumsError.throttled
        default: throw AlbumsError.invalidResponse
        }
    }

    public nonisolated static func previousAlbumRatingRequest(
        project: ProjectName, entry: HistoryEntry, rating: Int, notes: String
    ) throws -> URLRequest {
        guard (1...5).contains(rating) else { throw AlbumsError.invalidRating }
        var request = URLRequest(url: url("api", project.value, entry.album.uuid, "rate"))
        request.timeoutInterval = 15
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(RatingBody(
            rating: rating, notes: notes, generatedAlbumId: entry.id
        ))
        return request
    }

    public func ratePreviousAlbum(project: ProjectName, entry: HistoryEntry, rating: Int, notes: String) async throws {
        let request = try Self.previousAlbumRatingRequest(project: project, entry: entry, rating: rating, notes: notes)
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode),
              (try? JSONDecoder().decode(RatingResponse.self, from: data)) != nil
        else { throw AlbumsError.ratingRejected }
    }

    private nonisolated static func url(_ components: String...) -> URL {
        components.reduce(URL(string: "https://\(ProjectName.host)")!) { $0.appending(component: $1) }
    }

    private struct RatingBody: Encodable {
        let rating: Int
        let notes: String
        let generatedAlbumId: String
        var fromHistoryView = false
        var isUserAlbum = false
    }

    private struct RatingResponse: Decodable {
        let allAlbumsRated: Bool
    }
}
