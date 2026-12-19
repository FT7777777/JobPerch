import Foundation

/// Separators between clauses are interchangeable; spaces inside quotes are not.
func normalizedSearchQuerySpacing(_ query: String) -> String {
    var key = ""
    var quoted = false
    var separator = false
    for character in query.trimmingCharacters(in: .whitespacesAndNewlines) {
        if !quoted && character.isWhitespace {
            separator = true
            continue
        }
        if separator && !key.isEmpty { key.append(" ") }
        separator = false
        key.append(character)
        if character == "\"" { quoted.toggle() }
    }
    return key
}


/// Saves only the typed result query. Other list settings and job alerts
/// are independent, so applying a shortcut never starts a network scan.
public struct PinnedQueries: Equatable, Sendable {
    /// Keep the shared shortcuts menu responsive and the preference payload bounded.
    public static let maximumSavedQueries = 50
    public static let maximumQueryUTF8Length = 512
    public private(set) var queries: [String] = []

    private static func queryKey(_ query: String) -> String {
        normalizedSearchQuerySpacing(query).lowercased()
    }

    func isFirst(_ query: String) -> Bool {
        guard let first = queries.first else { return false }
        return Self.queryKey(first) == Self.queryKey(query)
    }

    public init(data: Data = Data()) {
        guard let values = try? JSONDecoder().decode([String].self, from: data) else { return }
        var seen = Set<String>()
        for value in values {
            let text = value.trimmingCharacters(in: .whitespacesAndNewlines)
            if !text.isEmpty, text.utf8.count <= Self.maximumQueryUTF8Length,
               queries.count < Self.maximumSavedQueries,
               seen.insert(Self.queryKey(text)).inserted { queries.append(text) }
        }
    }

    public var data: Data { (try? JSONEncoder().encode(queries)) ?? Data() }

    public func contains(_ query: String) -> Bool {
        let key = Self.queryKey(query)
        return queries.contains { Self.queryKey($0) == key }
    }

    public mutating func pin(_ query: String) {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, text.utf8.count <= Self.maximumQueryUTF8Length,
              queries.count < Self.maximumSavedQueries, !contains(text) else { return }
        queries.insert(text, at: 0)
    }

    /// Add a query when the list is full, explicitly replacing its least-recent pin.
    /// Existing pins move to the top without removing any other query.
    public mutating func pinReplacingOldest(_ query: String) {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, text.utf8.count <= Self.maximumQueryUTF8Length else { return }
        if contains(text) {
            moveToTop(text)
            return
        }
        if queries.count >= Self.maximumSavedQueries { queries.removeLast() }
        pin(text)
    }

    public mutating func moveToTop(_ query: String) {
        let key = Self.queryKey(query)
        guard let index = queries.firstIndex(where: { Self.queryKey($0) == key }), index > 0 else { return }
        let text = queries.remove(at: index)
        queries.insert(text, at: 0)
    }

    /// Edit a pin in place. Reject empty or duplicate queries without changing the original order.
    @discardableResult public mutating func replace(_ old: String, with updated: String) -> Bool {
        let key = Self.queryKey(old)
        let text = updated.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, text.utf8.count <= Self.maximumQueryUTF8Length,
              let index = queries.firstIndex(where: { Self.queryKey($0) == key }) else { return false }
        let updatedKey = Self.queryKey(text)
        guard !queries.indices.contains(where: { $0 != index && Self.queryKey(queries[$0]) == updatedKey }) else { return false }
        queries[index] = text
        return true
    }

    public mutating func remove(_ query: String) {
        let key = Self.queryKey(query)
        queries.removeAll { Self.queryKey($0) == key }
    }
}

struct ResultShortcut: Identifiable, Sendable {
    enum Category: String, CaseIterable, Sendable {
        case recency = "Recent & closing"
        case pay = "Pay & applications"
        case work = "Work setup & eligibility"
        case role = "Roles & qualifications"
    }

    let category: Category
    let label: String
    let icon: String
    let query: String
    var id: String { query }

    static func canCombine(with current: String) -> Bool {
        let typed = current.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let end = typed.last, end != ":", end != "|", end != "-" else { return false }
        return typed.filter { $0 == "\"" }.count.isMultiple(of: 2)
    }

    /// Join independent clauses without altering the existing query's quoted phrases or OR terms.
    func appending(to current: String) -> String? {
        guard Self.canCombine(with: current) else { return nil }
        let typed = current.trimmingCharacters(in: .whitespacesAndNewlines)
        let existing = normalizedSearchQuerySpacing(typed).lowercased()
        let shortcut = normalizedSearchQuerySpacing(query).lowercased()
        guard existing != shortcut, !existing.hasSuffix(" " + shortcut) else { return nil }
        return typed + " " + query
    }

    static let examples: [ResultShortcut] = [
        .init(category: .recency, label: "New with listed pay", icon: "sparkles", query: "is:new has:pay -is:expired"),
        .init(category: .pay, label: "Remote · $20/hr and up", icon: "house", query: "mode:remote minpay:20 -is:expired"),
        .init(category: .recency, label: "Posted in the last 24 hours", icon: "clock", query: "posted:24h -is:expired"),
        .init(category: .recency, label: "Closing in the next week", icon: "calendar", query: "closing:7d"),
        .init(category: .recency, label: "Direct applications closing in 3 days", icon: "calendar.badge.clock", query: "closing:3d has:direct"),
        .init(category: .recency, label: "First found in the last 24 hours", icon: "clock.arrow.circlepath", query: "seen:24h -is:retained -is:expired"),
        .init(category: .pay, label: "Apply in about 10 minutes", icon: "stopwatch", query: "maxapply:10 -is:expired"),
        .init(category: .role, label: "No degree required", icon: "graduationcap", query: "degree:none -is:expired"),
        .init(category: .role, label: "Customer service or member support", icon: "headphones", query: #"title:"customer service"|"member support" -is:expired"#),
        .init(category: .role, label: "Phone, chat or email support", icon: "message", query: #"title:"call center"|"contact center"|"chat support"|"email support"|"phone support"|"customer care" -is:expired"#),
        .init(category: .recency, label: "Paid roles posted this week", icon: "calendar", query: "posted:7d has:pay -is:expired"),
        .init(category: .pay, label: "Quick applications with pay", icon: "timer", query: "has:pay maxapply:10 -is:expired"),
        .init(category: .role, label: "Claims or billing", icon: "doc.text", query: "title:claims|billing -is:expired"),
        .init(category: .role, label: "Chat or email roles", icon: "bubble.left.and.bubble.right", query: #"title:chat|email -is:expired"#),
        .init(category: .pay, label: "Part-time jobs with pay", icon: "clock.badge.checkmark", query: #"type:"part time"|parttime has:pay -is:expired"#),
        .init(category: .recency, label: "Retrieved today with pay", icon: "arrow.clockwise", query: "retrieved:24h has:pay -is:expired"),
        .init(category: .role, label: "Entry level · direct application", icon: "briefcase", query: "is:entrylevel has:direct -is:expired"),
        .init(category: .pay, label: "Paid time off and health insurance", icon: "calendar.badge.checkmark", query: "has:pto has:healthinsurance -is:expired"),
        .init(category: .pay, label: "Paid training with listed pay", icon: "graduationcap", query: "has:paidtraining has:pay -is:expired"),
        .init(category: .pay, label: "Retirement benefits", icon: "banknote", query: "has:retirement -is:expired"),
        .init(category: .work, label: "Equipment and health insurance", icon: "heart.text.square", query: "has:equipment has:healthinsurance -is:expired"),
        .init(category: .work, label: "Education and location stated", icon: "graduationcap", query: "has:education has:location -is:expired"),
        .init(category: .role, label: "Pay and education stated", icon: "doc.text.magnifyingglass", query: "has:pay has:education -is:expired"),
        .init(category: .pay, label: "Hourly pay estimate and application link", icon: "dollarsign.circle", query: "has:hourlypay has:application -is:expired"),
        .init(category: .work, label: "Hybrid · pay and location listed", icon: "building.2", query: "mode:hybrid has:pay has:location -is:expired"),
        .init(category: .work, label: "In-office · pay and location listed", icon: "building", query: "mode:in-office has:pay has:location -is:expired"),
        .init(category: .work, label: "Remote with recorded state coverage", icon: "map", query: "mode:remote has:stateeligibility -is:expired"),
        .init(category: .work, label: "Remote · U.S.-wide eligibility listed", icon: "globe.americas", query: "mode:remote is:nationwide -is:expired"),
        .init(category: .role, label: "Requirements and pay available", icon: "checklist", query: "has:requirements has:pay -is:expired"),
        .init(category: .work, label: "Remote with limited state coverage", icon: "map.fill", query: "is:restrictedremote -is:expired")
    ]
}

#if canImport(SwiftUI)
import SwiftUI

public struct SearchShortcutsMenu: View {
    @Binding private var query: String
    @AppStorage("jobperch.pinnedQueries.v1") private var data = Data()
    @State private var previous: String?
    @State private var editPin: String?
    @State private var editedQuery = ""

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

    private func canReplacePin(_ old: String) -> Bool {
        var pins = PinnedQueries(data: data)
        return pins.replace(old, with: editedQuery)
    }

    @ViewBuilder private func shortcutGroups(adding: Bool) -> some View {
        ForEach(ResultShortcut.Category.allCases, id: \.self) { category in
            Menu(category.rawValue) {
                ForEach(ResultShortcut.examples.filter { $0.category == category }) { item in
                    let updated: String? = adding ? item.appending(to: query) : item.query
                    Button {
                        if let updated { select(updated) }
                    } label: {
                        Label(item.label, systemImage: item.icon)
                    }
                    .disabled(updated == nil)
                }
            }
        }
    }

    public var body: some View {
        Menu {
            let pins = PinnedQueries(data: data)
            let current = query.trimmingCharacters(in: .whitespacesAndNewlines)
            if pins.contains(current) {
                if !pins.isFirst(current) {
                    Button { changePins { $0.moveToTop(current) } } label: {
                        Label("Move pinned search to top", systemImage: "arrow.up.to.line")
                    }
                }
                Button { changePins { $0.remove(current) } } label: {
                    Label("Unpin current search", systemImage: "pin.slash")
                }
            } else if pins.queries.count >= PinnedQueries.maximumSavedQueries {
                Button {
                    changePins { $0.pinReplacingOldest(current) }
                } label: {
                    Label("Pin search, replacing oldest", systemImage: "pin.badge.plus")
                }
                .disabled(current.isEmpty || current.utf8.count > PinnedQueries.maximumQueryUTF8Length)
                .help("Removes the oldest pinned query to make room.")
            } else {
                Button { changePins { $0.pin(current) } } label: {
                    Label("Pin search text", systemImage: "pin")
                }.disabled(current.isEmpty || current.utf8.count > PinnedQueries.maximumQueryUTF8Length)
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
                Section("Pinned on this device · up to \(PinnedQueries.maximumSavedQueries)") {
                    ForEach(pins.queries, id: \.self) { text in
                        Button { select(text) } label: { Text(verbatim: text) }
                    }
                    Menu("Edit a pinned search") {
                        ForEach(pins.queries, id: \.self) { text in
                            Button { editedQuery = text; editPin = text } label: { Text(verbatim: text) }
                        }
                    }
                    Menu("Unpin a search") {
                        ForEach(pins.queries, id: \.self) { text in
                            Button { changePins { $0.remove(text) } } label: { Text(verbatim: text) }
                        }
                    }
                }
            }
            Section("Filter current results") {
                shortcutGroups(adding: false)
                if ResultShortcut.canCombine(with: current) {
                    Menu("Add to current search") { shortcutGroups(adding: true) }
                } else if !current.isEmpty {
                    Text("Finish the current filter to add a shortcut.")
                }
            }
        } label: {
            Label("Search shortcuts", systemImage: "magnifyingglass.circle")
        }
        .alert("Edit pinned search", isPresented: Binding(get: { editPin != nil }, set: { if !$0 { editPin = nil } }), presenting: editPin) { old in
            TextField("Search query", text: $editedQuery)
            Button("Save") {
                var pins = PinnedQueries(data: data)
                if pins.replace(old, with: editedQuery) { data = pins.data }
            }.disabled(!canReplacePin(old))
            Button("Cancel", role: .cancel) {}
        } message: { _ in Text("Use a nonempty query that is not already pinned. Current results won’t change.") }
    }
}

public struct JobSearchHelpExample: Identifiable, Sendable {
    public let query: String
    public let explanation: String
    public var id: String { query }
    public init(_ query: String, _ explanation: String) {
        self.query = query
        self.explanation = explanation
    }
}

/// A cross-platform guide to local result filters. Choosing an example only
/// refines the current list; it never starts a network search.
public struct SearchQueryGuide: View {
    @Binding private var query: String
    @State private var isPresented = false

    public static let examples = [
        JobSearchHelpExample(#"title:"customer service" -sales"#, "Customer service titles without sales"),
        JobSearchHelpExample("mode:remote minpay:20", "Remote jobs with at least $20/hour listed"),
        JobSearchHelpExample("posted:7d has:pay", "Jobs posted in the last seven days with pay"),
    ]

    public init(query: Binding<String>) { _query = query }

    public var body: some View {
        Button { isPresented = true } label: {
            Label("Search help", systemImage: "questionmark.circle")
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Search query help")
        .popover(isPresented: $isPresented, arrowEdge: .bottom) {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Search current results").font(.headline)
                    Text("These filters work on the jobs already loaded. They don’t start another network search.")
                        .font(.subheadline).foregroundStyle(.secondary)
                    VStack(alignment: .leading, spacing: 8) {
                        syntax("Words", "customer service")
                        syntax("Exact phrase", #""customer service""#)
                        syntax("Fields", "title:, company:, skill:, location:, benefit:")
                        syntax("Work and pay", "mode:remote, state:CA, minpay:20, maxpay:35")
                        syntax("Dates", "posted:7d, seen:24h, retrieved:24h, closing:7d")
                        syntax("Combine", "Use - to exclude and | for alternatives")
                    }
                    Divider()
                    Text("Try an example").font(.subheadline.bold())
                    ForEach(Self.examples) { example in
                        Button {
                            query = example.query
                            isPresented = false
                        } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(example.explanation).font(.subheadline)
                                Text(example.query).font(.caption.monospaced()).foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .padding(.vertical, 3)
                    }
                }
                .padding(16)
                .frame(maxWidth: 380, alignment: .leading)
            }
            .frame(maxHeight: 480)
        }
    }

    @ViewBuilder private func syntax(_ title: String, _ sample: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(title).font(.caption.bold()).frame(width: 82, alignment: .leading)
            Text(sample).font(.caption.monospaced()).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}

#endif
