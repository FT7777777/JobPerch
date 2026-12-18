import Foundation

/// Saves only the typed result query. Other list settings and job alerts
/// are independent, so applying a shortcut never starts a network scan.
public struct PinnedQueries: Equatable, Sendable {
    public private(set) var queries: [String] = []

    public init(data: Data = Data()) {
        guard let values = try? JSONDecoder().decode([String].self, from: data) else { return }
        var seen = Set<String>()
        for value in values {
            let text = value.trimmingCharacters(in: .whitespacesAndNewlines)
            if !text.isEmpty, seen.insert(text.lowercased()).inserted { queries.append(text) }
        }
    }

    public var data: Data { (try? JSONEncoder().encode(queries)) ?? Data() }

    public func contains(_ query: String) -> Bool {
        let key = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return queries.contains { $0.lowercased() == key }
    }

    public mutating func pin(_ query: String) {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !contains(text) else { return }
        queries.insert(text, at: 0)
    }

    public mutating func moveToTop(_ query: String) {
        let key = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard let index = queries.firstIndex(where: { $0.lowercased() == key }), index > 0 else { return }
        let text = queries.remove(at: index)
        queries.insert(text, at: 0)
    }

    public mutating func remove(_ query: String) {
        let key = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        queries.removeAll { $0.lowercased() == key }
    }
}

struct ResultShortcut: Identifiable, Sendable {
    let label: String
    let icon: String
    let query: String
    var id: String { query }

    static let examples: [ResultShortcut] = [
        .init(label: "New with listed pay", icon: "sparkles", query: "is:new has:pay -is:expired"),
        .init(label: "Remote · $20/hr and up", icon: "house", query: "mode:remote minpay:20 -is:expired"),
        .init(label: "Posted in the last 24 hours", icon: "clock", query: "posted:24h -is:expired"),
        .init(label: "Closing in the next week", icon: "calendar", query: "closing:7d"),
        .init(label: "Apply in about 10 minutes", icon: "stopwatch", query: "maxapply:10 -is:expired"),
        .init(label: "No degree required", icon: "graduationcap", query: "degree:none -is:expired"),
        .init(label: "Customer service or member support", icon: "headphones", query: #"title:"customer service"|"member support" -is:expired"#),
        .init(label: "Phone, chat or email support", icon: "message", query: #"title:"call center"|"contact center"|"chat support"|"email support"|"phone support"|"customer care" -is:expired"#),
        .init(label: "Paid roles posted this week", icon: "calendar", query: "posted:7d has:pay -is:expired"),
        .init(label: "Quick applications with pay", icon: "timer", query: "has:pay maxapply:10 -is:expired"),
        .init(label: "Claims or billing", icon: "doc.text", query: "title:claims|billing -is:expired"),
        .init(label: "Chat or email roles", icon: "bubble.left.and.bubble.right", query: #"title:chat|email -is:expired"#),
        .init(label: "Part-time jobs with pay", icon: "clock.badge.checkmark", query: #"type:"part time"|parttime has:pay -is:expired"#),
        .init(label: "Retrieved today with pay", icon: "arrow.clockwise", query: "retrieved:24h has:pay -is:expired"),
        .init(label: "Entry level · direct application", icon: "briefcase", query: "is:entrylevel has:direct -is:expired"),
        .init(label: "Equipment and health insurance", icon: "heart.text.square", query: "has:equipment has:healthinsurance -is:expired"),
        .init(label: "Education and location stated", icon: "graduationcap", query: "has:education has:location -is:expired"),
        .init(label: "Pay and education stated", icon: "doc.text.magnifyingglass", query: "has:pay has:education -is:expired")
    ]
}

#if canImport(SwiftUI)
import SwiftUI

public struct SearchShortcutsMenu: View {
    @Binding private var query: String
    @AppStorage("jobperch.pinnedQueries.v1") private var data = Data()
    @State private var previous: String?

    public init(query: Binding<String>) { _query = query }

    private func select(_ text: String) {
        guard text != query else { return }
        previous = query
        query = text
    }

    private func changePins(_ update: (inout PinnedQueries) -> Void) {
        var pins = PinnedQueries(data: data)
        update(&pins)
        data = pins.data
    }

    public var body: some View {
        Menu {
            let pins = PinnedQueries(data: data)
            let current = query.trimmingCharacters(in: .whitespacesAndNewlines)
            if pins.contains(current) {
                if pins.queries.first?.lowercased() != current.lowercased() {
                    Button { changePins { $0.moveToTop(current) } } label: {
                        Label("Move pinned search to top", systemImage: "arrow.up.to.line")
                    }
                }
                Button { changePins { $0.remove(current) } } label: {
                    Label("Unpin current search", systemImage: "pin.slash")
                }
            } else {
                Button { changePins { $0.pin(current) } } label: {
                    Label("Pin search text", systemImage: "pin")
                }.disabled(current.isEmpty)
            }
            if !current.isEmpty {
                Button { select("") } label: { Label("Clear search text", systemImage: "xmark.circle") }
            }
            if let previous, !previous.isEmpty, previous != query {
                Button {
                    query = previous
                    self.previous = nil
                } label: { Label("Restore previous search", systemImage: "arrow.uturn.backward") }
            }
            if !pins.queries.isEmpty {
                Section("Pinned on this device") {
                    ForEach(pins.queries, id: \.self) { text in
                        Button { select(text) } label: { Text(verbatim: text) }
                    }
                    Menu("Unpin a search") {
                        ForEach(pins.queries, id: \.self) { text in
                            Button { changePins { $0.remove(text) } } label: { Text(verbatim: text) }
                        }
                    }
                }
            }
            Section("Filter current results") {
                ForEach(ResultShortcut.examples) { item in
                    Button { select(item.query) } label: { Label(item.label, systemImage: item.icon) }
                }
            }
        } label: {
            Label("Search shortcuts", systemImage: "magnifyingglass.circle")
        }
    }
}
#endif
