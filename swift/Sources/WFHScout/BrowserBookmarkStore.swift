import Foundation
import SwiftUI
import ScoutCore

@MainActor
final class BrowserBookmarkStore: ObservableObject {
    @Published private(set) var entries: [BrowserBookmark] = []
    private let file: URL

    init(directory: URL) {
        file = directory.appendingPathComponent("application-browser-bookmarks.json")
        if let data = try? Data(contentsOf: file),
           let decoded = try? JSONDecoder().decode([BrowserBookmark].self, from: data) {
            var seen = Set<String>()
            entries = Array(orderedBrowserBookmarks(decoded.filter { item in
                guard let url = URL(string: item.url), browserHistoryAddress(url) == item.url else { return false }
                return seen.insert(item.id).inserted
            }).prefix(200))
        }
    }

    func contains(_ url: URL) -> Bool {
        guard let address = browserHistoryAddress(url) else { return false }
        return entries.contains { $0.url == address }
    }

    func save(_ url: URL, name: String) -> Bool {
        guard let next = updatedBrowserBookmarks(entries, url: url, name: name),
              let address = browserHistoryAddress(url), next.contains(where: { $0.id == address }) else { return false }
        return persist(next)
    }

    func edit(_ id: String, name: String? = nil, pinned: Bool? = nil) -> Bool {
        guard let next = editedBrowserBookmark(entries, id: id, name: name, pinned: pinned) else { return false }
        return persist(next)
    }

    func remove(_ id: String) -> Bool {
        persist(entries.filter { $0.id != id })
    }

    private func persist(_ next: [BrowserBookmark]) -> Bool {
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(next).write(to: file, options: .atomic)
            entries = next
            return true
        } catch { return false }
    }

    func clear() -> Bool {
        do {
            if FileManager.default.fileExists(atPath: file.path) { try FileManager.default.removeItem(at: file) }
            entries = []
            return true
        } catch { return false }
    }
}
