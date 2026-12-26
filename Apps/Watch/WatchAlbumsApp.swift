import AlbumsCore
import SwiftUI

@main
struct WatchAlbumsApp: App {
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
                        if project.paused == true {
                            Label("Project paused", systemImage: "pause.circle")
                                .font(.footnote)
                        }
                        Text("\(project.ratedCount) albums rated")
                            .font(.footnote).foregroundStyle(.secondary)
                        Section("Previous album") {
                            if let entry = project.previousAlbum {
                                if entry.rating != nil {
                                    Text("Previous album has already been rated")
                                } else {
                                    AlbumHeading(album: entry.album)
                                    RatingForm(initialNotes: entry.review ?? "", busy: store.isBusy) { stars, notes in
                                        try await store.ratePreviousAlbum(entry, stars: stars, notes: notes)
                                    }
                                    .id(entry.id)
                                }
                            } else {
                                Text("No previous album yet")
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
                .navigationTitle("NanoAlbums")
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
                Text("1001albumsgenerator.com/")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                TextField("project path", text: $input)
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
                Text("Project path")
            } footer: {
                if error == nil, ProjectName.isShareAddress(input) {
                    Text(AlbumsError.shareAddress.localizedDescription)
                }
            }
            if !onboarding, let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String {
                Section("About") { Text("Version \(version)") }
            }
        }
        .navigationTitle(onboarding ? "Connect" : "Settings")
        .onAppear { input = store.name?.value ?? "" }
    }
}

private struct RatingForm: View {
    @State private var stars = 0
    @State private var notes: String
    @State private var error: String?
    let busy: Bool
    let submit: (Int, String) async throws -> Void

    init(initialNotes: String, busy: Bool, submit: @escaping (Int, String) async throws -> Void) {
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
