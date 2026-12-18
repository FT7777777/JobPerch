import SwiftUI

/// The full changelog ships with the app, so viewing past updates works offline.
public struct ReleaseHistoryView: View {
    private let current: String
    @State private var history: [ReleaseNotes]?
    @State private var expanded: Set<String> = []
    @State private var query = ""

    public init(current: String = AppInfo.version) {
        self.current = current
    }

    public var body: some View {
        Group {
            if let history {
                let shown = searchReleaseHistory(history, query: query)
                if shown.isEmpty {
                    if history.isEmpty {
                        ContentUnavailableView("No release notes in this build", systemImage: "doc.text",
                                               description: Text("Check the project’s GitHub releases for update notes."))
                    } else {
                        ContentUnavailableView.search(text: query)
                    }
                } else {
                    List {
                        Section {
                            ForEach(shown) { release in
                                DisclosureGroup(isExpanded: Binding(
                                    get: { expanded.contains(release.id) },
                                    set: { if $0 { expanded.insert(release.id) } else { expanded.remove(release.id) } }
                                )) {
                                    ForEach(Array(release.lines.enumerated()), id: \.offset) { _, note in
                                        Text(note.hasPrefix("  • ") ? String(note.dropFirst(4)) : note)
                                            .padding(.leading, note.hasPrefix("  • ") ? 12 : 0)
                                            .fixedSize(horizontal: false, vertical: true)
                                            .textSelection(.enabled)
                                    }
                                } label: {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text("Version \(release.version)").font(.headline)
                                        if !release.date.isEmpty {
                                            Text(release.date).font(.caption).foregroundStyle(.secondary)
                                        }
                                    }
                                    .accessibilityElement(children: .combine)
                                }
                            }
                        } header: {
                            Text("Installed: \(current) · \(history.count.formatted()) releases")
                        }
                    }
                }
            } else {
                ProgressView("Loading release notes…")
            }
        }
        .navigationTitle("What's New")
        .searchable(text: $query, prompt: "Find a version or change")
        .task(id: current) {
            let installed = current
            let loaded = await Task.detached(priority: .userInitiated) {
                releaseHistory(current: installed, in: bundledReleaseNotes())
            }.value
            guard !Task.isCancelled else { return }
            history = loaded
            expanded = Set(loaded.first.map { [$0.id] } ?? [])
        }
    }
}
