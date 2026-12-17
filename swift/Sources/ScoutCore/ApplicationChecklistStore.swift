import Foundation
import SwiftUI

@MainActor
public final class ApplicationChecklistStore: ObservableObject {
    @Published private var entries: [String: BrowserApplicationProgress] = [:]
    private let file: URL?
    public var memoryOnly: Bool { file == nil }

    public init(directory: URL?) {
        file = directory?.appendingPathComponent("application-browser-progress.json")
        if let file, let data = try? Data(contentsOf: file),
           let saved = try? JSONDecoder().decode([String: BrowserApplicationProgress].self, from: data) {
            entries = boundedBrowserApplicationProgress(saved)
        }
    }

    public func entry(for id: String) -> BrowserApplicationProgress {
        entries[id] ?? BrowserApplicationProgress()
    }

    public func setStep(_ step: BrowserApplicationStep, checked: Bool, id: String) -> Bool {
        var item = entry(for: id)
        if checked { item.completed.insert(step) } else { item.completed.remove(step) }
        return save(item, id: id)
    }

    public func saveNotes(_ text: String, id: String) -> Bool {
        var item = entry(for: id)
        item.notes = String(text.prefix(2000))
        return save(item, id: id)
    }

    private func save(_ value: BrowserApplicationProgress, id: String) -> Bool {
        var next = entries
        var item = value
        item.updated = Date()
        if item.completed.isEmpty && item.notes.isEmpty { next.removeValue(forKey: id) }
        else { next[id] = item }
        return persist(boundedBrowserApplicationProgress(next))
    }

    public func reset(_ id: String) -> Bool {
        var next = entries
        next.removeValue(forKey: id)
        return persist(next)
    }

    private func persist(_ next: [String: BrowserApplicationProgress]) -> Bool {
        if let file {
            do {
                try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
                try JSONEncoder().encode(next).write(to: file, options: .atomic)
            } catch { return false }
        }
        entries = next
        return true
    }
}
