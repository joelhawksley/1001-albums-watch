import AlbumsCore
import Foundation
import Observation

@MainActor
@Observable
final class ProjectStore {
    private struct Snapshot: Codable {
        var project: Project
        var fetchedAt: Date
        var pending: [PendingRating] = []
    }

    private let defaults: UserDefaults
    private let api = AlbumsAPI()
    private var snapshot: Snapshot?
    private(set) var name: ProjectName?
    private(set) var isBusy = false
    private(set) var message: String?

    var project: Project? { snapshot?.project }
    var pendingCount: Int { snapshot?.pending.count ?? 0 }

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
        let pending = try load(selected)?.pending ?? []
        try save(Snapshot(project: fresh, fetchedAt: .now, pending: pending), for: selected)
        defaults.set(selected.value, forKey: "selectedProject")
        name = selected
        message = nil
        await syncPending(for: selected)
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
            try save(Snapshot(project: fresh, fetchedAt: .now, pending: snapshot?.pending ?? []), for: name)
            message = nil
            await syncPending(for: name)
        } catch AlbumsError.throttled where !explicit {
            return
        } catch {
            if !Task.isCancelled { message = Self.describe(error) }
        }
    }

    func pendingRating(for album: Album) -> PendingRating? {
        snapshot?.pending.first { $0.albumID == album.uuid }
    }

    func pendingRating(for entry: HistoryEntry) -> PendingRating? {
        guard let snapshot else { return nil }
        return snapshot.pending.first { $0.matchingEntry(in: snapshot.project)?.id == entry.id }
    }

    func queue(_ album: Album, stars: Int, notes: String) throws {
        guard let name, var snapshot, !isBusy, snapshot.project.currentAlbum?.uuid == album.uuid else {
            throw AlbumsError.ratingRejected
        }
        snapshot.pending.removeAll { $0.albumID == album.uuid }
        snapshot.pending.append(PendingRating(album: album, value: stars, notes: notes, history: snapshot.project.history))
        try save(snapshot, for: name)
    }

    func rate(_ entry: HistoryEntry, stars: Int, notes: String) async throws {
        guard let name, !isBusy,
              project?.history.contains(where: { $0.id == entry.id && $0.rating == nil }) == true
        else { throw AlbumsError.ratingRejected }
        isBusy = true
        defer { isBusy = false }
        try await submit(entry, stars: stars, notes: notes, for: name)
        message = nil
    }

    private func syncPending(for name: ProjectName) async {
        guard let snapshot else { return }
        // Only sync against freshly fetched history, never against a cached entry.
        for rating in snapshot.pending {
            guard let entry = rating.matchingEntry(in: snapshot.project) else { continue }
            do {
                if entry.rating == nil {
                    try await submit(entry, stars: rating.value, notes: rating.notes, for: name)
                    return
                }
                try updateRating(entry, for: name)
            } catch {
                if !Task.isCancelled {
                    message = "A queued rating couldn’t sync. \(Self.describe(error))"
                }
                return
            }
        }
    }

    private func submit(_ entry: HistoryEntry, stars: Int, notes: String, for name: ProjectName) async throws {
        try await api.rate(project: name, entry: entry, rating: stars, notes: notes)
        try updateRating(entry, for: name, stars: stars, notes: notes)
    }

    private func updateRating(_ entry: HistoryEntry, for name: ProjectName, stars: Int? = nil, notes: String = "") throws {
        guard var snapshot else { throw AlbumsError.invalidResponse }
        let original = snapshot.project
        snapshot.pending.removeAll { $0.matchingEntry(in: original)?.id == entry.id }
        if let stars { snapshot.project.markRated(entry, value: stars, notes: notes) }
        try save(snapshot, for: name)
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
