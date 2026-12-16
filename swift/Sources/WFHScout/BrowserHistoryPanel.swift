import SwiftUI
import ScoutCore

struct BrowserHistoryPanel: View {
    @ObservedObject var session: ApplicationWebSession
    @ObservedObject var history: BrowserHistoryStore
    @ObservedObject var bookmarks: BrowserBookmarkStore
    @Binding var query: String
    @Binding var isPresented: Bool
    @State private var period: BrowserHistoryPeriod = .all
    @State private var pendingRemoval: Set<String> = []
    @State private var confirmRemoval = false
    @State private var error = ""

    private var groups: [BrowserHistoryDay] {
        groupedBrowserHistory(history.entries, query: query, period: period)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Browser history", systemImage: "clock.arrow.circlepath").font(.sTitle3.bold())
                Spacer()
                Text("\(groups.reduce(0) { $0 + $1.entries.count }) pages")
                    .font(.sCaption).foregroundStyle(.secondary)
            }
            TextField("Search websites or paths", text: $query).textFieldStyle(.roundedBorder)
            HStack {
                Picker("Period", selection: $period) {
                    ForEach(BrowserHistoryPeriod.allCases) { value in Text(value.title).tag(value) }
                }
                Spacer()
                Menu("Clear…") {
                    Button("Clear displayed pages", role: .destructive) {
                        prepareRemoval(Set(groups.flatMap { $0.entries.map(\.id) }))
                    }.disabled(groups.isEmpty)
                    Button("Clear all history", role: .destructive) {
                        prepareRemoval(Set(history.entries.map(\.id)))
                    }.disabled(history.entries.isEmpty)
                }
            }
            if groups.isEmpty {
                Text(history.entries.isEmpty ? "No saved browsing history." : "No matching pages.")
                    .font(.sCallout).foregroundStyle(.secondary)
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 10) {
                        ForEach(groups) { group in
                            Text(group.day.formatted(date: .abbreviated, time: .omitted))
                                .font(.sCaption.bold()).foregroundStyle(.secondary)
                            ForEach(group.entries) { entry in historyRow(entry) }
                        }
                    }
                }
            }
            if !error.isEmpty { Text(error).font(.sCaption).foregroundStyle(.red) }
            Text("History excludes common sign-in paths, query strings and fragments, but paths may still contain sensitive details. Clearing history does not clear cookies, bookmarks or job records.")
                .font(.sCaption).foregroundStyle(.secondary)
        }.padding(16).frame(width: 440, height: 480)
            .confirmationDialog("Remove \(pendingRemoval.count) history entries?", isPresented: $confirmRemoval) {
                Button("Remove history", role: .destructive) {
                    error = history.remove(ids: pendingRemoval) ? "" : "Could not remove history entries."
                    pendingRemoval = []
                }
                Button("Cancel", role: .cancel) { pendingRemoval = [] }
            } message: { Text("Only the selected saved history entries will be removed.") }
    }

    private func prepareRemoval(_ ids: Set<String>) {
        guard !ids.isEmpty else { return }
        pendingRemoval = ids
        confirmRemoval = true
    }

    private func historyRow(_ entry: BrowserHistoryEntry) -> some View {
        HStack(spacing: 8) {
            Button {
                session.navigate(entry.url)
                isPresented = false
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(URL(string: entry.url)?.host ?? entry.url).font(.sHeadline)
                    Text(entry.url).font(.sCaption).lineLimit(1).truncationMode(.middle)
                    Text(entry.visited.formatted(date: .omitted, time: .shortened))
                        .font(.sCaption2).foregroundStyle(.secondary)
                }.frame(maxWidth: .infinity, alignment: .leading)
            }.buttonStyle(.plain).help(entry.url)
            Menu {
                Button("Open separately") {
                    if let url = URL(string: entry.url) {
                        session.openSeparatePage(url)
                        isPresented = false
                    }
                }.disabled(session.hasPopup || session.trackerProtectionUpdating)
                Button("Bookmark page") {
                    if let url = URL(string: entry.url), bookmarks.save(url, name: url.host ?? "Website") {
                        error = ""
                    } else { error = "Could not save bookmark." }
                }.disabled(URL(string: entry.url).map { bookmarks.contains($0) } ?? true)
                Button("Copy address") { copyText(entry.url) }
                Divider()
                Button("Remove from history", role: .destructive) {
                    error = history.remove(entry.id) ? "" : "Could not remove history entry."
                }
            } label: { Image(systemName: "ellipsis.circle") }
                .menuStyle(.borderlessButton)
                .accessibilityLabel("History actions")
        }
    }
}
