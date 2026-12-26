import Foundation

public struct ProjectName: Hashable, Sendable {
    public static let host = "1001albumsgenerator.com"
    public let value: String

    public init(_ input: String) throws {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let slug: String
        if text.contains("://") || text.lowercased().hasPrefix("\(Self.host)/") {
            let address = text.contains("://") ? text : "https://\(text)"
            guard let url = URLComponents(string: address),
                  ["https", "http"].contains(url.scheme?.lowercased() ?? ""),
                  url.host?.lowercased() == Self.host,
                  url.user == nil, url.password == nil, url.port == nil,
                  let path = url.percentEncodedPath.wholeMatch(of: #/\/([A-Za-z0-9_-]+)\/?/#)
            else { throw AlbumsError.invalidAddress }
            slug = String(path.1)
        } else {
            let path = text.wholeMatch(of: #/\/?([^\/]+)\/?/#)
            slug = path.map { String($0.1) } ?? ""
        }
        guard slug.wholeMatch(of: #/[A-Za-z0-9_-]+/#) != nil,
              !["shares", "api"].contains(slug.lowercased())
        else { throw AlbumsError.invalidAddress }
        value = slug.lowercased()
    }
}

public struct Album: Codable, Sendable {
    public struct Artwork: Codable, Sendable {
        public let url: URL
        public let width: Int
    }

    public let uuid: String
    public let name: String
    public let artist: String
    public let releaseDate: String?
    public let images: [Artwork]?

    public func artwork(width: Int) -> URL? {
        let options = (images ?? []).filter { $0.url.scheme == "https" }.sorted { $0.width < $1.width }
        return (options.first { $0.width >= width } ?? options.last)?.url
    }
}

public struct HistoryEntry: Codable, Identifiable, Sendable {
    public let generatedAlbumId: String
    public let album: Album
    public private(set) var rating: Int?
    public private(set) var review: String?
    public let generatedAt: String

    public var id: String { generatedAlbumId }

    private enum CodingKeys: String, CodingKey {
        case generatedAlbumId, album, rating, review, generatedAt
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        generatedAlbumId = try values.decode(String.self, forKey: .generatedAlbumId)
        album = try values.decode(Album.self, forKey: .album)
        review = try values.decodeIfPresent(String.self, forKey: .review)
        generatedAt = try values.decode(String.self, forKey: .generatedAt)
        do {
            let number = try values.decodeIfPresent(Int.self, forKey: .rating)
            rating = number.flatMap { (1...5).contains($0) ? $0 : nil }
        } catch {
            guard (try? values.decode(String.self, forKey: .rating)) == "did-not-listen" else { throw error }
            rating = nil
        }
    }

    fileprivate mutating func markRated(_ value: Int, notes: String) {
        rating = value
        review = notes
    }
}

public struct Project: Codable, Sendable {
    public let paused: Bool?
    public private(set) var history: [HistoryEntry]

    public var ratedCount: Int { history.count { $0.rating != nil } }
    public var previousAlbum: HistoryEntry? { history.max { $0.generatedAt < $1.generatedAt } }

    public mutating func markRated(_ entry: HistoryEntry, value: Int, notes: String) {
        guard let index = history.firstIndex(where: { $0.id == entry.id }) else { return }
        history[index].markRated(value, notes: notes)
    }
}
