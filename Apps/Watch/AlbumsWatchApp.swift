import AlbumsCore
import SwiftUI

@main
struct AlbumsWatchApp: App {
    @State private var store = ProjectStore()

    var body: some Scene {
        WindowGroup {
            HomeView(store: store)
        }
    }
}

private struct HomeView: View {
    let store: ProjectStore
    @Environment(\.scenePhase) private var scenePhase
    @State private var settings = false

    var body: some View {
        NavigationStack {
            if store.name == nil {
                ProjectForm(store: store, onboarding: true)
            } else {
                List {
                    if let message = store.message {
                        Text(message).font(.footnote).foregroundStyle(.orange)
                    }
                    if let project = store.project {
                        if project.paused {
                            Label("Project paused", systemImage: "pause.circle")
                                .font(.footnote)
                        }
                        if let album = project.currentAlbum {
                            Section("Today’s album") {
                                AlbumHeading(album: album)
                                if let queued = store.pendingRating(for: album) {
                                    Label("\(queued.value)/5 saved on watch", systemImage: "clock")
                                    Text("Syncs when the album moves to history and you open the app online.")
                                        .font(.footnote).foregroundStyle(.secondary)
                                } else {
                                    RatingForm(initialNotes: project.currentAlbumNotes ?? "", busy: store.isBusy) { stars, notes in
                                        try store.queue(album, stars: stars, notes: notes)
                                    }
                                    .id(album.uuid)
                                }
                            }
                        } else {
                            Text("No album has been generated yet.")
                        }
                        NavigationLink {
                            HistoryView(store: store)
                        } label: {
                            VStack(alignment: .leading) {
                                Text("History")
                                Text("\(project.ratedCount) albums rated").font(.footnote).foregroundStyle(.secondary)
                                if store.pendingCount > 0 {
                                    Text("\(store.pendingCount) waiting to sync").font(.footnote).foregroundStyle(.secondary)
                                }
                            }
                        }
                    } else if store.isBusy {
                        ProgressView("Loading project")
                    }
                    Button("Refresh", systemImage: "arrow.clockwise") {
                        Task { await store.refresh(explicit: true) }
                    }
                    .disabled(store.isBusy)
                }
                .navigationTitle("Albums")
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { settings = true } label: {
                            Image(systemName: "gearshape")
                        }
                        .accessibilityLabel("Settings")
                    }
                }
                .sheet(isPresented: $settings) {
                    NavigationStack { ProjectForm(store: store, onboarding: false) }
                }
            }
        }
        .task(id: scenePhase) {
            if scenePhase == .active { await store.refresh() }
        }
    }
}

private struct ProjectForm: View {
    let store: ProjectStore
    let onboarding: Bool
    @Environment(\.dismiss) private var dismiss
    @State private var input = ""
    @State private var error: String?

    var body: some View {
        List {
            Section {
                TextField("URL or project name", text: $input)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                if let error { Text(error).font(.footnote).foregroundStyle(.orange) }
                Button(onboarding ? "Connect" : "Test & Save") {
                    Task {
                        error = nil
                        do {
                            try await store.connect(input)
                            if !onboarding { dismiss() }
                        } catch {
                            self.error = ProjectStore.describe(error)
                        }
                    }
                }
                .disabled(input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || store.isBusy)
                if store.isBusy { ProgressView("Checking project") }
            } header: {
                Text("Project")
            } footer: {
                Text("Use your 1001 Albums Generator project URL, not a share link.")
            }
            if !onboarding, let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String {
                Section("About") { Text("Version \(version)") }
            }
        }
        .navigationTitle(onboarding ? "Connect" : "Settings")
        .onAppear { input = store.name?.address ?? "" }
    }
}

private struct HistoryView: View {
    let store: ProjectStore

    var body: some View {
        List {
            if let project = store.project {
                Section {
                    Text("\(project.ratedCount) albums rated")
                    if project.history.isEmpty { Text("No past albums yet.").foregroundStyle(.secondary) }
                }
                ForEach(project.newestFirst) { entry in
                    NavigationLink {
                        HistoryDetail(store: store, entry: entry)
                    } label: {
                        HStack {
                            Cover(album: entry.album, size: 36)
                            VStack(alignment: .leading) {
                                Text(entry.album.name)
                                Text(entry.album.artist).foregroundStyle(.secondary)
                                if let rating = entry.rating {
                                    Label("\(rating)/5", systemImage: "star.fill")
                                } else if store.pendingRating(for: entry) != nil {
                                    Text("Waiting to sync")
                                } else {
                                    Text("Not rated")
                                }
                            }
                            .font(.footnote)
                        }
                    }
                }
            }
        }
        .navigationTitle("History")
    }
}

private struct HistoryDetail: View {
    let store: ProjectStore
    let entry: HistoryEntry

    var body: some View {
        let current = store.project?.history.first { $0.id == entry.id } ?? entry
        let pending = store.pendingRating(for: current)
        List {
            AlbumHeading(album: current.album)
            if let rating = current.rating {
                Label("Rated \(rating)/5", systemImage: "star.fill")
                if let review = current.review, !review.isEmpty { Text(review) }
            } else {
                RatingForm(initialStars: pending?.value ?? 0, initialNotes: pending?.notes ?? current.review ?? "", busy: store.isBusy) { stars, notes in
                    try await store.rate(current, stars: stars, notes: notes)
                }
            }
        }
        .navigationTitle("Past album")
    }
}

private struct RatingForm: View {
    @State private var stars: Int
    @State private var notes: String
    @State private var error: String?
    let busy: Bool
    let submit: (Int, String) async throws -> Void

    init(initialStars: Int = 0, initialNotes: String, busy: Bool, submit: @escaping (Int, String) async throws -> Void) {
        _stars = State(initialValue: initialStars)
        _notes = State(initialValue: initialNotes)
        self.busy = busy
        self.submit = submit
    }

    var body: some View {
        HStack(spacing: 0) {
            ForEach(1...5, id: \.self) { value in
                Button { stars = value } label: {
                    Image(systemName: value <= stars ? "star.fill" : "star")
                        .foregroundStyle(.yellow)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(value) out of 5 stars")
                .accessibilityAddTraits(stars == value ? .isSelected : [])
            }
        }
        TextField("Add a note (optional)", text: $notes)
        if let error { Text(error).font(.footnote).foregroundStyle(.orange) }
        Button("Rate") {
            Task {
                error = nil
                do {
                    try await submit(stars, notes)
                } catch {
                    self.error = ProjectStore.describe(error)
                }
            }
        }
        .disabled(stars == 0 || busy)
    }
}

private struct AlbumHeading: View {
    let album: Album

    var body: some View {
        VStack(spacing: 5) {
            Cover(album: album, size: 104)
            Text(album.name).font(.headline)
            Text(album.artist).foregroundStyle(.secondary)
            if let year = album.releaseDate, !year.isEmpty {
                Text(year).font(.footnote).foregroundStyle(.secondary)
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
    }
}

private struct Cover: View {
    let album: Album
    let size: CGFloat
    @Environment(\.displayScale) private var scale

    var body: some View {
        AsyncImage(url: album.artwork(width: Int(size * scale))) { phase in
            if let image = phase.image {
                image.resizable().scaledToFill()
            } else {
                Image(systemName: "music.note")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(.secondary.opacity(0.2))
            }
        }
        .frame(width: size, height: size)
        .clipShape(.rect(cornerRadius: 6))
        .accessibilityHidden(true)
    }
}
