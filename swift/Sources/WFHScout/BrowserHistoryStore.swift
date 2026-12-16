import Foundation
import SwiftUI
import ScoutCore

@MainActor
final class BrowserHistoryStore: ObservableObject {
    @Published private(set) var entries: [BrowserHistoryEntry] = []
    private let file: URL

    init(directory: URL) {
        file = directory.appendingPathComponent("application-browser-history.json")
        if let data = try? Data(contentsOf: file),
           let saved = try? JSONDecoder().decode([BrowserHistoryEntry].self, from: data) {
            let cutoff = Date().addingTimeInterval(-90 * 86_400)
            var seen = Set<String>()
            entries = Array(saved.sorted { $0.visited > $1.visited }.filter { item in
                guard item.visited >= cutoff, let url = URL(string: item.url),
                      browserHistoryAddress(url) == item.url else { return false }
                return seen.insert(item.url).inserted
            }.prefix(300))
            // Remove expired records from disk on startup, not just from the UI.
            if entries != saved, let pruned = try? JSONEncoder().encode(entries) {
                try? pruned.write(to: file, options: .atomic)
            }
        }
    }

    func record(_ url: URL) {
        let next = updatedBrowserHistory(entries, visit: url)
        guard next != entries else { return }
        do {
            let data = try JSONEncoder().encode(next)
            try data.write(to: file, options: .atomic)
            entries = next
        } catch {
            // History is optional; failure must not interrupt the application.
        }
    }

    func remove(_ id: String) -> Bool { remove(ids: [id]) }

    func remove(ids: Set<String>) -> Bool {
        let next = entries.filter { !ids.contains($0.id) }
        guard next != entries else { return true }
        do {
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
