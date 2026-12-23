import AlbumsCore
import Foundation
import Observation

@MainActor
@Observable
final class ProjectStore {
    private struct Snapshot: Codable {
        var project: Project
        var fetchedAt: Date
    }

    private let defaults: UserDefaults
    private let api = AlbumsAPI()
    private var snapshot: Snapshot?
    private(set) var name: ProjectName?
    private(set) var isBusy = false
    private(set) var message: String?

    var project: Project? { snapshot?.project }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let slug = defaults.string(forKey: "selectedProject") {
            do {
                let selected = try ProjectName(slug)
                name = selected
                snapshot = try load(selected)
            } catch {
                message = "Couldn’t load the saved project. Refresh to try again."
            }
        }
    }

    func connect(_ input: String) async throws {
        guard !isBusy else { throw AlbumsError.throttled }
        let selected = try ProjectName(input)
        isBusy = true
        defer { isBusy = false }
        let fresh = try await api.fetch(selected)
        try save(Snapshot(project: fresh, fetchedAt: .now), for: selected)
        defaults.set(selected.value, forKey: "selectedProject")
        name = selected
        message = nil
    }

    func refresh(explicit: Bool = false) async {
        guard let name, !isBusy else { return }
        if let fetchedAt = snapshot?.fetchedAt,
           Date.now.timeIntervalSince(fetchedAt) < AlbumsAPI.refreshInterval {
            if explicit { message = AlbumsError.throttled.localizedDescription }
            return
        }
        isBusy = true
        defer { isBusy = false }
        do {
            let fresh = try await api.fetch(name)
            try save(Snapshot(project: fresh, fetchedAt: .now), for: name)
            message = nil
        } catch AlbumsError.throttled where !explicit {
            return
        } catch {
            if !Task.isCancelled { message = Self.describe(error) }
        }
    }

    func ratePreviousAlbum(_ entry: HistoryEntry, stars: Int, notes: String) async throws {
        guard let name, var snapshot, !isBusy,
              let previous = snapshot.project.previousAlbum, previous.id == entry.id, previous.rating == nil
        else { throw AlbumsError.ratingRejected }
        isBusy = true
        defer { isBusy = false }
        try await api.ratePreviousAlbum(project: name, entry: previous, rating: stars, notes: notes)
        snapshot.project.markRated(previous, value: stars, notes: notes)
        try save(snapshot, for: name)
        message = nil
    }

    private func load(_ name: ProjectName) throws -> Snapshot? {
        guard let data = defaults.data(forKey: "project.\(name.value)") else { return nil }
        return try JSONDecoder().decode(Snapshot.self, from: data)
    }

    private func save(_ snapshot: Snapshot, for name: ProjectName) throws {
        defaults.set(try JSONEncoder().encode(snapshot), forKey: "project.\(name.value)")
        self.snapshot = snapshot
    }

    static func describe(_ error: Error) -> String {
        if let error = error as? URLError {
            if error.code == .notConnectedToInternet || error.code == .networkConnectionLost {
                return "You’re offline. Check your connection and try again."
            }
            if error.code == .timedOut {
                return "The connection timed out. Try again."
            }
        }
        if error is DecodingError { return AlbumsError.invalidResponse.localizedDescription }
        return error.localizedDescription
    }
}
