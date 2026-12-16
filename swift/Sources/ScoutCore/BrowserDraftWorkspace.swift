import Foundation

/// Temporary drafts, deliberately not Codable or written to disk.
public struct BrowserDraftWorkspace: Sendable {
    public private(set) var selected = "cover"
    public private(set) var drafts: [String: String] = [:]
    public private(set) var edited: Set<String> = []
    public init() {}

    public mutating func select(_ key: String, initial: String) {
        selected = key
        if drafts[key] == nil { drafts[key] = initial }
    }

    public mutating func edit(_ text: String) {
        drafts[selected] = text
        edited.insert(selected)
    }

    public mutating func resetCurrent(to text: String) {
        drafts[selected] = text
        edited.remove(selected)
    }
}
