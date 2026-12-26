import Foundation

public struct ProjectName: Hashable, Sendable {
    public static let host = "1001albumsgenerator.com"
    public let value: String

    private static let hosts: Set = [host, "www.\(host)"]

    public init(_ input: String) throws {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let lowercased = text.lowercased()
        let path: String
        if text.contains("://") || Self.hosts.contains(where: { lowercased == $0 || lowercased.hasPrefix("\($0)/") }) {
            let address = text.contains("://") ? text : "https://\(text)"
            guard let url = URLComponents(string: address),
                  ["https", "http"].contains(url.scheme?.lowercased() ?? ""),
                  Self.hosts.contains(url.host?.lowercased() ?? ""),
                  url.user == nil, url.password == nil, url.port == nil
            else { throw AlbumsError.invalidAddress }
            path = url.percentEncodedPath
        } else {
            path = String(text.prefix { $0 != "?" && $0 != "#" })
        }
        // Project pages live at /<project>, with subpages such as /<project>/history.
        let segments = path.split(separator: "/")
        if Self.isShareRoute(segments) { throw AlbumsError.shareAddress }
        let slug = segments.first.map { $0.lowercased() } ?? ""
        guard slug.wholeMatch(of: #/[a-z0-9_-]+/#) != nil, !["api", "stats", "shares", "albums"].contains(slug)
        else { throw AlbumsError.invalidAddress }
        value = slug
    }

    // Share links seen on the site: /shares/<24-hex id>[/<year>] and /albums/<Spotify id>/<album slug>.
    private static func isShareRoute(_ segments: [Substring]) -> Bool {
        switch segments.first?.lowercased() {
        case "shares":
            return (2...3).contains(segments.count)
                && segments[1].wholeMatch(of: #/[0-9a-fA-F]{24}/#) != nil
                && (segments.count == 2 || segments[2].wholeMatch(of: #/[0-9]{4}/#) != nil)
        case "albums":
            return segments.count == 3
                && segments[1].wholeMatch(of: #/[A-Za-z0-9]{22}/#) != nil
                && segments[2].wholeMatch(of: #/[A-Za-z0-9_%-]+/#) != nil
        default:
            return false
        }
    }

    public static func isShareAddress(_ input: String) -> Bool {
        do {
            _ = try ProjectName(input)
            return false
        } catch {
            return error as? AlbumsError == .shareAddress
        }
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
