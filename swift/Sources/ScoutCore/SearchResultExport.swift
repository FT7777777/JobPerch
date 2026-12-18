import Foundation
import SwiftUI
import UniformTypeIdentifiers

public enum SearchResultExport {
    public static func csv(_ jobs: [Job]) -> Data {
        func cell(_ text: String) -> String {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            let dangerous = trimmed.first.map { "=+-@".contains($0) } ?? false
            let safe = dangerous || text.hasPrefix("\t") || text.hasPrefix("\r") || text.hasPrefix("\n") ? "'" + text : text
            return "\"" + safe.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        let date = ISO8601DateFormatter()
        var data = Data("\u{FEFF}Title,Company,Job category,Employment type,Work arrangement,Location,Eligibility,Pay,Hourly pay,Posted,Closing date,Source,Application URL,Original URL,Summary,First seen,Last retrieved,Eligible states,Education,Experience,Benefits,Skills\r\n".utf8)
        for job in jobs {
            var fields: [String] = [job.title, job.company, job.category, job.jobType, job.workMode.rawValue, job.location, job.scope, job.pay]
            fields.append(job.payHourly > 0 ? String(job.payHourly) : "")
            fields.append(job.posted.map { date.string(from: $0) } ?? "")
            fields.append(job.closes.map { date.string(from: $0) } ?? "")
            fields.append(contentsOf: [job.source, job.applyURL, job.url, job.summary])
            fields.append(job.firstSeen.map { date.string(from: $0) } ?? "")
            fields.append(job.lastRetrieved.map { date.string(from: $0) } ?? "")
            fields.append(job.eligibleStateCodes?.joined(separator: "; ") ?? "")
            fields.append(job.degree)
            fields.append(job.reqs.experience.joined(separator: "; "))
            fields.append(job.reqs.benefits.joined(separator: "; "))
            fields.append(job.skills.joined(separator: "; "))
            data.append(contentsOf: (fields.map(cell).joined(separator: ",") + "\r\n").utf8)
        }
        return data
    }
    public static func text(_ jobs: [Job]) -> Data {
        var data = Data("JobPerch — \(jobs.count) results\n\n".utf8)
        for (index, job) in jobs.enumerated() {
            if index > 0 { data.append(contentsOf: "\n\n".utf8) }
            let block = ["\(index + 1). \(job.title)", job.company,
                         [job.workMode.rawValue, job.location, job.pay].filter { !$0.isEmpty }.joined(separator: " · "),
                         job.summary, job.applyURL].filter { !$0.isEmpty }.joined(separator: "\n")
            data.append(contentsOf: block.utf8)
        }
        return data
    }

    public static func filename(_ name: String, date: Date = Date()) -> String {
        let safe = name.components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }.joined(separator: "-")
        let stamp = ISO8601DateFormatter().string(from: date).replacingOccurrences(of: ":", with: "-")
        return String((safe.isEmpty ? "JobPerch-results" : safe).prefix(80)) + "-" + stamp
    }

    public static func json(_ jobs: [Job]) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(jobs)
    }
}

public struct PerchResultControls: View {
    @Binding var filters: ResultFilters
    @Binding var newOnly: Bool
    @Binding var hideClosed: Bool

    public init(filters: Binding<ResultFilters>, newOnly: Binding<Bool>, hideClosed: Binding<Bool>) {
        _filters = filters
        _newOnly = newOnly
        _hideClosed = hideClosed
    }

    public var body: some View {
        Group {
            Toggle("Only new jobs", isOn: $newOnly)
            Toggle("Hide closed jobs", isOn: $hideClosed)
            Toggle("Pay listed", isOn: $filters.knownPayOnly)
            Toggle("Direct application link", isOn: $filters.directLinkOnly)
            Toggle("Entry level", isOn: $filters.entryLevelOnly)
            Toggle("Equipment provided", isOn: $filters.equipmentProvidedOnly)
            Picker("Posted within", selection: $filters.postedWithinDays) {
                Text("Any time").tag(0)
                ForEach([1,3,7,14,30], id: \.self) { Text("\($0) days").tag($0) }
            }
            Picker("Minimum hourly pay", selection: $filters.minHourlyPay) {
                Text("Any").tag(0.0)
                ForEach([15,20,25,30,40,50], id: \.self) { Text("$\($0)").tag(Double($0)) }
            }
        }
        Menu("Work arrangement") {
            ForEach(WorkMode.allCases, id: \.self) { mode in
                Toggle(mode.rawValue, isOn: Binding(get: { filters.detail.workModes.contains(mode.rawValue) }, set: { on in
                    var detail = filters.detail
                    detail.workModes.removeAll { $0 == mode.rawValue }
                    if on { detail.workModes.append(mode.rawValue) }
                    filters.detail = detail
                }))
            }
            Button("All arrangements") { filters.detail.workModes = [] }
        }
        Menu("Employment type") {
            choices(["Full-time", "Part-time", "Contract", "Temporary", "Seasonal", "Internship", "Not stated"], selection: $filters.employmentTypes)
        }
        Menu("Benefits (require all)") {
            choices(["Health insurance", "Dental", "Vision", "401(k)", "Paid time off", "Paid training", "Tuition help", "Sign-on bonus", "Bonuses", "Home office stipend", "Paid weekly", "Parental leave", "Employee perks"], selection: $filters.benefits)
        }
        Menu("Schedule (match any)") {
            choices(["Monday–Friday", "Day shift", "Evening shift", "Night shift", "Overnight shift", "Flexible schedule", "Weekends", "Rotating shifts", "Swing shift", "On call"], selection: $filters.schedules)
        }
        Toggle("Known posting date only", isOn: $filters.detail.knownPostedOnly)
        Picker("Last retrieved within", selection: $filters.detail.retrievedWithinDays) {
            Text("Any time").tag(0)
            ForEach([1,3,7,14,30], id: \.self) { Text("\($0) days").tag($0) }
        }
        Picker("Maximum hourly pay", selection: $filters.maxHourlyPay) {
            Text("Any").tag(0.0)
            ForEach([15,20,25,30,40,50,75,100], id: \.self) { Text("$\($0)").tag(Double($0)) }
        }
        Picker("Application time", selection: $filters.detail.maxApplyMinutes) {
            Text("Any duration").tag(0)
            ForEach([5,10,15,30], id: \.self) { Text("Up to \($0) min").tag($0) }
        }
        Picker("Minimum rating", selection: $filters.detail.minRating) {
            Text("Any rating").tag(0.0)
            ForEach([2,3,4,5,6], id: \.self) { Text("\($0) stars").tag(Double($0)) }
        }
        Picker("Closing within", selection: $filters.closingWithinDays) {
            Text("Any deadline").tag(0)
            ForEach([1,3,7,14], id: \.self) { Text("\($0) days").tag($0) }
        }
    }

    private func choices(_ values: [String], selection: Binding<[String]>) -> some View {
        Group {
            ForEach(values, id: \.self) { value in
                Toggle(value, isOn: Binding(get: { selection.wrappedValue.contains(value) }, set: { enabled in
                    var selected = selection.wrappedValue.filter { $0 != value }
                    if enabled { selected.append(value) }
                    selection.wrappedValue = selected
                }))
            }
            Button("Clear selection") { selection.wrappedValue = [] }
        }
    }
}

public enum SnapshotChange: String, CaseIterable, Sendable {
    case added = "Added"
    case removed = "Missing from this search"
    case updated = "Changed details"
    case unchanged = "Unchanged"
    case retained = "In both searches"
}

public struct SnapshotComparisonCounts: Equatable, Sendable {
    public var added = 0, removed = 0, updated = 0, retained = 0

    public subscript(_ change: SnapshotChange) -> Int {
        switch change {
        case .added: return added
        case .removed: return removed
        case .updated: return updated
        case .unchanged: return retained - updated
        case .retained: return retained
        }
    }
}

struct ArchiveSnapshotStats: Equatable, Sendable {
    let total: Int
    let new: Int
    let employers: Int
    init(_ snapshot: SavedSearchSnapshot) {
        var seen = Set<String>(), companies = Set<String>(), fresh = 0
        for job in snapshot.jobs where seen.insert(job.id).inserted {
            if job.isNew { fresh += 1 }
            let employer = job.company.trimmingCharacters(in: .whitespacesAndNewlines).folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            if !employer.isEmpty { companies.insert(employer) }
        }
        total = seen.count
        new = fresh
        employers = companies.count
    }
}

public struct SavedSearchSnapshot: Codable, Identifiable, Sendable {
    public let id: UUID
    public var name: String
    public let savedAt: Date
    public let jobs: [Job]
    /// NEW badges are a historical snapshot, not current listing freshness.
    var containsNewJobs: Bool {
        var seen = Set<String>()
        return jobs.contains { seen.insert($0.id).inserted && $0.isNew }
    }
    var newJobCount: Int {
        var seen = Set<String>()
        return jobs.reduce(into: 0) { count, job in
            if seen.insert(job.id).inserted && job.isNew { count += 1 }
        }
    }
    /// Count a listing ID once, including when an older archive contains
    /// repeated rows. The first stored version retains its scan priority.
    private var uniqueJobs: [Job] {
        var seen = Set<String>()
        return jobs.filter { seen.insert($0.id).inserted }
    }

    /// All terms must occur in one saved job, not across unrelated rows.
    static func job(_ job: Job, matches terms: [String]) -> Bool {
        let text = job.title + " " + job.company
        return terms.allSatisfy {
            text.range(of: $0, options: [.caseInsensitive, .diacriticInsensitive]) != nil
        }
    }

    func containsJob(matching terms: [String]) -> Bool {
        guard !terms.isEmpty else { return false }
        var ids = Set<String>()
        for job in jobs {
            if Task.isCancelled { return false }
            if ids.insert(job.id).inserted, Self.job(job, matches: terms) { return true }
        }
        return false
    }

    func matchingSavedJobs(_ terms: [String]) -> [Job] {
        guard !terms.isEmpty else { return uniqueJobs }
        var ids = Set<String>()
        var matches: [Job] = []
        for job in jobs {
            if Task.isCancelled { break }
            if ids.insert(job.id).inserted, Self.job(job, matches: terms) { matches.append(job) }
        }
        return matches
    }

    struct ComparisonBaseline {
        let snapshot: SavedSearchSnapshot
        let sameName: Bool
    }

    func suggestedBaseline(from candidates: [SavedSearchSnapshot]) -> ComparisonBaseline? {
        func normalized(_ name: String) -> String {
            name.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        }
        let nameKey = normalized(name)
        var newest: SavedSearchSnapshot?, named: SavedSearchSnapshot?
        func isNewer(_ candidate: SavedSearchSnapshot, than existing: SavedSearchSnapshot?) -> Bool {
            guard let existing else { return true }
            if candidate.savedAt != existing.savedAt { return candidate.savedAt > existing.savedAt }
            return candidate.id.uuidString < existing.id.uuidString
        }
        for candidate in candidates where candidate.id != id && candidate.savedAt <= savedAt {
            if isNewer(candidate, than: newest) { newest = candidate }
            if !nameKey.isEmpty,
               normalized(candidate.name).compare(nameKey, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame,
               isNewer(candidate, than: named) {
                named = candidate
            }
        }
        if let named { return ComparisonBaseline(snapshot: named, sameName: true) }
        return newest.map { ComparisonBaseline(snapshot: $0, sameName: false) }
    }

    public func additions(since earlier: SavedSearchSnapshot) -> [Job] {
        let known = Set(earlier.jobs.lazy.map(\.id))
        return uniqueJobs.filter { !known.contains($0.id) }
    }

    private static func normalizedLabels(_ values: [String]) -> Set<String> {
        Set(values.map { $0.split(whereSeparator: \.isWhitespace).joined(separator: " ").lowercased() }.filter { !$0.isEmpty })
    }

    private static func labelsChanged(_ old: [String], _ new: [String]) -> Bool {
        old != new && normalizedLabels(old) != normalizedLabels(new)
    }

    public static func differences(from old: Job, to job: Job) -> [String] {
        var changes: [String] = []
        func record(_ label: String, _ before: String, _ after: String) {
            changes.append("\(label) · \(before.isEmpty ? "Unlisted" : before) → \(after.isEmpty ? "Unlisted" : after)")
        }
        func recordLabels(_ label: String, _ before: [String], _ after: [String]) {
            if labelsChanged(before, after) {
                record(label, before.joined(separator: ", "), after.joined(separator: ", "))
            }
        }
        if old.title != job.title { record("Title", old.title, job.title) }
        if old.company != job.company { record("Employer", old.company, job.company) }
        if old.jobType != job.jobType { record("Employment type", old.jobType, job.jobType) }
        if old.category != job.category { record("Category", old.category, job.category) }
        if old.scope != job.scope { record("Eligibility", old.scope, job.scope) }
        if old.location != job.location { record("Location", old.location, job.location) }
        if old.workMode != job.workMode { record("Arrangement", old.workMode.rawValue, job.workMode.rawValue) }
        if old.pay != job.pay { record("Pay", old.pay, job.pay) }
        else if old.payHourly != job.payHourly { record("Rate", hourlyText(old.payHourly), hourlyText(job.payHourly)) }
        if old.closes != job.closes { record("Deadline", old.closes?.formatted() ?? "", job.closes?.formatted() ?? "") }
        if old.degree != job.degree { record("Education", old.degree, job.degree) }
        recordLabels("Eligible states", old.eligibleStateCodes ?? [], job.eligibleStateCodes ?? [])
        recordLabels("Experience", old.reqs.experience, job.reqs.experience)
        recordLabels("Schedule", old.reqs.schedule, job.reqs.schedule)
        recordLabels("Equipment", old.reqs.setup, job.reqs.setup)
        recordLabels("Benefits", old.reqs.benefits, job.reqs.benefits)
        recordLabels("Other requirements", old.reqs.other, job.reqs.other)
        recordLabels("Skills", old.skills, job.skills)
        return changes
    }

    private static func detailsChanged(from old: Job, to job: Job) -> Bool {
        old.pay != job.pay || old.payHourly != job.payHourly || old.closes != job.closes ||
        old.location != job.location || old.workMode != job.workMode || old.title != job.title ||
        old.company != job.company || old.jobType != job.jobType || old.category != job.category || old.scope != job.scope ||
        old.degree != job.degree || labelsChanged(old.eligibleStateCodes ?? [], job.eligibleStateCodes ?? []) ||
        labelsChanged(old.reqs.experience, job.reqs.experience) || labelsChanged(old.reqs.schedule, job.reqs.schedule) ||
        labelsChanged(old.reqs.setup, job.reqs.setup) || labelsChanged(old.reqs.benefits, job.reqs.benefits) ||
        labelsChanged(old.reqs.other, job.reqs.other) || labelsChanged(old.skills, job.skills)
    }

    public func comparisonCounts(since earlier: SavedSearchSnapshot) -> SnapshotComparisonCounts {
        let prior = Dictionary(earlier.jobs.lazy.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var currentIDs = Set<String>()
        currentIDs.reserveCapacity(jobs.count)
        var counts = SnapshotComparisonCounts()
        for job in jobs {
            guard currentIDs.insert(job.id).inserted else { continue }
            if let old = prior[job.id] {
                counts.retained += 1
                if Self.detailsChanged(from: old, to: job) { counts.updated += 1 }
            } else { counts.added += 1 }
        }
        counts.removed = prior.keys.reduce(0) { $0 + (currentIDs.contains($1) ? 0 : 1) }
        return counts
    }

    /// A shareable whole-snapshot report with before/after values, not application links.
    func comparisonReport(since earlier: SavedSearchSnapshot) -> Data {
        func singleLine(_ value: String) -> String {
            value.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        }
        let previous = Dictionary(earlier.jobs.lazy.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var counts = SnapshotComparisonCounts()
        var seen = Set<String>()
        var added: [Job] = [], changed: [Job] = []
        for job in jobs where seen.insert(job.id).inserted {
            if let old = previous[job.id] {
                counts.retained += 1
                if Self.detailsChanged(from: old, to: job) { changed.append(job) }
            } else { added.append(job) }
        }
        let removed = earlier.uniqueJobs.filter { !seen.contains($0.id) }
        counts.added = added.count; counts.updated = changed.count; counts.removed = removed.count
        var report = """
        JobPerch saved-search comparison
        Earlier: \(singleLine(earlier.name)) (\(earlier.savedAt.formatted(.iso8601)))
        Current: \(singleLine(name)) (\(savedAt.formatted(.iso8601)))

        Added: \(counts.added) · Missing: \(counts.removed) · Changed: \(counts.updated) · Unchanged: \(counts[.unchanged])
        Missing means absent from this snapshot, not necessarily closed.
        """
        for (change, jobs) in [(SnapshotChange.added, added), (.removed, removed), (.updated, changed)] {
            guard !jobs.isEmpty else { continue }
            report += "\n\n\(change.rawValue) (\(jobs.count))"
            for job in jobs {
                report += "\n- " + [job.title, job.company].map(singleLine).filter { !$0.isEmpty }.joined(separator: " · ")
                if change == .updated, let old = previous[job.id] {
                    for difference in Self.differences(from: old, to: job) {
                        report += "\n  " + singleLine(difference)
                    }
                }
            }
        }
        return Data((report + "\n").utf8)
    }

    public func compare(_ change: SnapshotChange, since earlier: SavedSearchSnapshot) -> [Job] {
        switch change {
        case .added: return additions(since: earlier)
        case .removed: return earlier.additions(since: self)
        case .retained:
            let ids = Set(earlier.jobs.lazy.map(\.id))
            return uniqueJobs.filter { ids.contains($0.id) }
        case .updated, .unchanged:
            let prior = Dictionary(earlier.jobs.lazy.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            return uniqueJobs.filter { job in
                guard let old = prior[job.id] else { return false }
                return Self.detailsChanged(from: old, to: job) == (change == .updated)
            }
        }
    }

    static func shortlist(named rawName: String, from shown: [Job]) -> SavedSearchSnapshot? {
        guard !shown.isEmpty else { return nil }
        let name = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return nil }
        var ids = Set<String>()
        return SavedSearchSnapshot(name: name, jobs: shown.filter { ids.insert($0.id).inserted })
    }

    public init(name: String, jobs: [Job]) {
        id = UUID()
        self.name = name
        savedAt = Date()
        self.jobs = jobs
    }
}

/// Individual atomic files keep manually saved results independent of history pruning.
public enum SavedSearchArchive {
    static func lastOpened(_ storedID: String, in snapshots: [SavedSearchSnapshot]) -> SavedSearchSnapshot? {
        guard let id = UUID(uuidString: storedID) else { return nil }
        return snapshots.first { $0.id == id }
    }

    private static func folder(_ directory: URL) -> URL {
        directory.appendingPathComponent("saved-searches", isDirectory: true)
    }
    private static func file(_ snapshot: SavedSearchSnapshot, in directory: URL) -> URL {
        folder(directory).appendingPathComponent(snapshot.id.uuidString + ".json")
    }
    public static func save(_ snapshot: SavedSearchSnapshot, in directory: URL) throws {
        try FileManager.default.createDirectory(at: folder(directory), withIntermediateDirectories: true)
        try JSONEncoder().encode(snapshot).write(to: file(snapshot, in: directory), options: .atomic)
    }
    public static func load(in directory: URL) throws -> [SavedSearchSnapshot] {
        try read(directory, skipUnreadable: false).snapshots
    }

    static func read(_ directory: URL, skipUnreadable: Bool) throws -> (snapshots: [SavedSearchSnapshot], skipped: Int) {
        let location = folder(directory)
        guard FileManager.default.fileExists(atPath: location.path) else { return ([], 0) }
        let files = try FileManager.default.contentsOfDirectory(at: location, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])
        let decoder = JSONDecoder()
        var saved: [SavedSearchSnapshot] = []
        var skipped = 0
        for url in files where url.pathExtension == "json" {
            do {
                saved.append(try decoder.decode(SavedSearchSnapshot.self, from: Data(contentsOf: url)))
            } catch {
                if !skipUnreadable { throw error }
                skipped += 1
            }
        }
        return (saved.sorted { $0.savedAt > $1.savedAt }, skipped)
    }
    public static func rename(_ snapshot: SavedSearchSnapshot, to name: String, in directory: URL) throws -> SavedSearchSnapshot {
        var updated = snapshot
        let cleaned = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty, cleaned != snapshot.name else { return snapshot }
        updated.name = cleaned
        try save(updated, in: directory)
        return updated
    }
    public static func remove(_ snapshot: SavedSearchSnapshot, in directory: URL) throws {
        try FileManager.default.removeItem(at: file(snapshot, in: directory))
    }
}

private struct ResultExportDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.commaSeparatedText, .json, .plainText] }
    var data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}

/// A review can be recorded only after the just-saved snapshot actually opens.
struct ImmediateArchiveReview {
    let snapshotID: UUID?
    private(set) var recorded = false

    mutating func opened(_ id: UUID) -> Bool {
        guard snapshotID == id, !recorded else { return false }
        recorded = true
        return true
    }
}

public struct SearchResultsActions: View {
    let directory: URL
    let all: [Job]
    let visible: [Job]?
    let query: String
    let onSave: () -> Void
    let onExport: (Bool) -> Void
    let onReview: () -> Void
    let onOpenApplication: ((Job) -> Void)?
    @State private var naming = false
    @State private var name = ""
    @State private var pending: [Job] = []
    private enum ArchiveRoute: Identifiable {
        case browse
        case review(UUID)

        var id: String { snapshotID?.uuidString ?? "browse" }
        var snapshotID: UUID? {
            if case let .review(id) = self { return id }
            return nil
        }
    }
    @State private var archive: ArchiveRoute?
    @State private var message = ""
    @State private var showMessage = false
    @State private var exportDocument: ResultExportDocument?
    @State private var exportType: UTType = .commaSeparatedText
    @State private var exporting = false
    @State private var preparing = false
    @State private var saving = false
    @State private var exportName = "JobPerch-results"
    public init(directory: URL, all: [Job], visible: [Job]?, query: String = "",
                onSave: @escaping () -> Void = {}, onExport: @escaping (Bool) -> Void = { _ in },
                onReview: @escaping () -> Void = {}, onOpenApplication: ((Job) -> Void)? = nil) {
        self.directory = directory
        self.all = all
        self.visible = visible
        self.query = query
        self.onSave = onSave
        self.onExport = onExport
        self.onReview = onReview
        self.onOpenApplication = onOpenApplication
    }
    public var body: some View {
        HStack {
            Menu {
                Button("All results (\(all.count))") { beginSave(all, filtered: false) }.disabled(all.isEmpty)
                if let visible {
                    Button("Filtered results (\(visible.count))") { beginSave(visible, filtered: true) }.disabled(visible.isEmpty)
                }
            } label: { Label(saving ? "Saving…" : "Save search", systemImage: "bookmark") }
            .disabled(saving)
            Menu {
                exportChoices(all, label: "All results")
                if let visible { exportChoices(visible, label: "Filtered results") }
            } label: { Label(preparing ? "Preparing…" : "Export", systemImage: "square.and.arrow.up") }
            .disabled(preparing || exporting)
            Button { archive = .browse } label: { Label("Saved searches", systemImage: "folder") }
        }
        .buttonStyle(.borderless)
        .alert("Save search results", isPresented: $naming) {
            TextField("Search name", text: $name)
            Button("Save") { saveSnapshot(review: false) }
            Button("Save and review") { saveSnapshot(review: true) }
            Button("Cancel", role: .cancel) { pending = [] }
        }
        .sheet(item: $archive) { route in
            SavedSearchArchiveView(directory: directory, onExport: onExport, reviewID: route.snapshotID,
                                   onReview: onReview, onSave: onSave, onOpenApplication: onOpenApplication)
        }
        .fileExporter(isPresented: $exporting, document: exportDocument, contentType: exportType, defaultFilename: exportName) { result in
            switch result {
            case .success: onExport(false)
            case .failure(let error): notify(error.localizedDescription)
            }
            exportDocument = nil
        }
        .alert("Search results", isPresented: $showMessage) { Button("OK", role: .cancel) {} } message: { Text(message) }
    }
    private func saveSnapshot(review: Bool) {
        guard !saving, !pending.isEmpty else { return }
        let title = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let snapshot = SavedSearchSnapshot(name: title.isEmpty ? "Search " + Date().formatted(date: .abbreviated, time: .shortened) : title, jobs: pending)
        pending = []
        saving = true
        Task {
            defer { saving = false }
            do {
                try await Task.detached(priority: .utility) { try SavedSearchArchive.save(snapshot, in: directory) }.value
                onSave()
                if review { archive = .review(snapshot.id) }
                else { notify("Saved \(snapshot.jobs.count) jobs.") }
            } catch { notify(error.localizedDescription) }
        }
    }

    private func beginSave(_ jobs: [Job], filtered: Bool) {
        guard !saving else { return }
        pending = jobs
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        name = filtered && !term.isEmpty ? String(term.prefix(80)) : ""
        naming = true
    }
    private func notify(_ text: String) { message = text; showMessage = true }
    @ViewBuilder private func exportChoices(_ jobs: [Job], label: String) -> some View {
        Menu("\(label) (\(jobs.count))") {
            Button("CSV (spreadsheet)") { prepare(jobs, type: .commaSeparatedText) }
            Button("JSON") { prepare(jobs, type: .json) }
            Button("Plain text") { prepare(jobs, type: .plainText) }
        }.disabled(jobs.isEmpty)
    }
    private func prepare(_ jobs: [Job], type: UTType) {
        guard !preparing, !exporting else { return }
        preparing = true
        let csv = type == .commaSeparatedText
        let plain = type == .plainText
        Task {
            defer { preparing = false }
            do {
                let data = try await Task.detached(priority: .utility) {
                    if csv { return SearchResultExport.csv(jobs) }
                    if plain { return SearchResultExport.text(jobs) }
                    return try SearchResultExport.json(jobs)
                }.value
                exportName = SearchResultExport.filename("JobPerch-results")
                exportType = type
                exportDocument = ResultExportDocument(data: data)
                exporting = true
            } catch { notify(error.localizedDescription) }
        }
    }
}

/// Local UUID-only history; no query or listing details are persisted here.
struct ArchiveOpenHistory {
    private(set) var ids: [UUID]

    init(stored: String, previous: String = "") {
        var seen = Set<UUID>()
        let restored = stored.split(separator: ",").compactMap { UUID(uuidString: String($0)) }
        let candidates = restored.isEmpty ? [UUID(uuidString: previous)].compactMap { $0 } : restored
        ids = Array(candidates.filter { seen.insert($0).inserted }.prefix(5))
    }

    var encoded: String { ids.map(\.uuidString).joined(separator: ",") }

    mutating func opened(_ id: UUID) {
        ids.removeAll { $0 == id }
        ids.insert(id, at: 0)
        if ids.count > 5 { ids.removeLast() }
    }

    mutating func remove(_ id: UUID) { ids.removeAll { $0 == id } }

    mutating func retain(_ available: Set<UUID>) {
        ids.removeAll { !available.contains($0) }
    }
}

enum ArchiveSnapshotPins {
    static let storageKey = "jobperch.favoriteSnapshots"

    static func ids(in data: Data) -> Set<UUID> {
        (try? JSONDecoder().decode(Set<UUID>.self, from: data)) ?? []
    }

    static func toggling(_ id: UUID, in data: Data) -> Data {
        var pins = ids(in: data)
        if !pins.insert(id).inserted { pins.remove(id) }
        return (try? JSONEncoder().encode(pins)) ?? data
    }
}

enum ArchiveSnapshotOrder: String, CaseIterable {
    case newest = "Newest first", oldest = "Oldest first", largest = "Largest first"
    case smallest = "Smallest first", name = "Name A–Z", recent = "Recently opened first"
    case newJobs = "Most new when saved"
    case employers = "Most employers"

    func ordered(_ snapshots: [SavedSearchSnapshot], pinned: Set<UUID>, recent: [UUID] = [],
                 stats: [UUID: ArchiveSnapshotStats] = [:]) -> [SavedSearchSnapshot] {
        let positions = Dictionary(recent.enumerated().map { ($1, $0) }, uniquingKeysWith: { first, _ in first })
        var counts = stats
        if self == .newJobs || self == .largest || self == .smallest || self == .employers {
            for snapshot in snapshots where counts[snapshot.id] == nil { counts[snapshot.id] = ArchiveSnapshotStats(snapshot) }
        }
        return snapshots.sorted { a, b in
            if pinned.contains(a.id) != pinned.contains(b.id) { return pinned.contains(a.id) }
            if self == .newJobs, let first = counts[a.id]?.new, let second = counts[b.id]?.new, first != second {
                return first > second
            }
            if self == .employers, let first = counts[a.id]?.employers, let second = counts[b.id]?.employers, first != second { return first > second }
            if self == .recent {
                let first = positions[a.id] ?? Int.max, second = positions[b.id] ?? Int.max
                if first != second { return first < second }
            }
            if (self == .largest || self == .smallest), let first = counts[a.id]?.total, let second = counts[b.id]?.total, first != second {
                return self == .largest ? first > second : first < second
            }
            if self == .name {
                let byName = a.name.localizedStandardCompare(b.name)
                if byName != .orderedSame { return byName == .orderedAscending }
            }
            if a.savedAt != b.savedAt { return self == .oldest ? a.savedAt < b.savedAt : a.savedAt > b.savedAt }
            return a.id.uuidString < b.id.uuidString
        }
    }
}

private struct SavedSearchArchiveView: View {
    let directory: URL
    let onExport: (Bool) -> Void
    let onReview: () -> Void
    let onSave: () -> Void
    let onOpenApplication: ((Job) -> Void)?
    @State private var review: ImmediateArchiveReview
    @State private var reviewDestination: UUID?
    @Environment(\.dismiss) private var dismiss
    @State private var snapshots: [SavedSearchSnapshot] = []
    @State private var snapshotStats: [UUID: ArchiveSnapshotStats] = [:]
    @State private var error = ""
    @State private var removing: SavedSearchSnapshot?
    @State private var renaming: SavedSearchSnapshot?
    @State private var renameText = ""
    @State private var renamePresented = false
    @State private var query = ""
    @State private var searchJobs = false

    init(directory: URL, onExport: @escaping (Bool) -> Void, reviewID: UUID?,
         onReview: @escaping () -> Void, onSave: @escaping () -> Void, onOpenApplication: ((Job) -> Void)?) {
        self.directory = directory
        self.onExport = onExport
        self.onReview = onReview
        self.onSave = onSave
        self.onOpenApplication = onOpenApplication
        _review = State(initialValue: ImmediateArchiveReview(snapshotID: reviewID))
    }

    private func archiveSaved(_ newSnapshot: SavedSearchSnapshot) {
        if !snapshots.contains(where: { $0.id == newSnapshot.id }) {
            snapshots.append(newSnapshot)
            snapshotStats[newSnapshot.id] = ArchiveSnapshotStats(newSnapshot)
        }
        onSave()
    }

    private struct JobSearch: Equatable, Sendable {
        let terms: [String]
        let ids: [UUID]
    }
    @State private var completedSearch: JobSearch?
    @State private var matchingSnapshots: Set<UUID> = []
    private var terms: [String] { query.split(whereSeparator: \.isWhitespace).map(String.init) }
    private var jobSearch: JobSearch? {
        guard searchJobs, !terms.isEmpty else { return nil }
        return JobSearch(terms: terms, ids: snapshots.map(\.id))
    }

    private func findJobs(_ request: JobSearch?) async {
        guard let request else { return }
        do {
            try await Task.sleep(for: .milliseconds(180))
            let input = snapshots
            let worker = Task.detached(priority: .userInitiated) {
                var matches = Set<UUID>()
                for snapshot in input {
                    if Task.isCancelled { break }
                    if snapshot.containsJob(matching: request.terms) { matches.insert(snapshot.id) }
                }
                return matches
            }
            let matches = await withTaskCancellationHandler {
                await worker.value
            } onCancel: {
                worker.cancel()
            }
            try Task.checkCancellation()
            matchingSnapshots = matches
            completedSearch = request
        } catch {}
    }

    @State private var order = ArchiveSnapshotOrder.newest
    @State private var pinnedOnly = false
    @State private var newJobsOnly = false
    @State private var recentlyOpenedOnly = false
    @State private var recentDays = 0
    @AppStorage(ArchiveSnapshotPins.storageKey) private var favorites = Data()
    @AppStorage("jobperch.lastOpenedSavedSearch") private var lastOpenedID = ""
    @AppStorage("jobperch.recentOpenedSavedSearches") private var recentOpenedIDs = ""
    @State private var loading = true
    @State private var managing = false
    private var openHistory: ArchiveOpenHistory {
        ArchiveOpenHistory(stored: recentOpenedIDs, previous: lastOpenedID)
    }

    private func updateOpenHistory(_ edit: (inout ArchiveOpenHistory) -> Void) {
        var history = openHistory
        edit(&history)
        recentOpenedIDs = history.encoded
        lastOpenedID = ""
    }

    private var pinned: Set<UUID> { ArchiveSnapshotPins.ids(in: favorites) }
    private func toggle(_ id: UUID) { favorites = ArchiveSnapshotPins.toggling(id, in: favorites) }
    private var visible: [SavedSearchSnapshot] {
        let ids = pinned
        let terms = self.terms
        let request = jobSearch
        let recentIDs = Set(openHistory.ids)
        let cutoff = recentDays > 0 ? Calendar.current.date(byAdding: .day, value: -recentDays, to: Date()) : nil
        let matches = snapshots.filter { item in
            if pinnedOnly && !ids.contains(item.id) { return false }
            if newJobsOnly && !(snapshotStats[item.id].map { $0.new > 0 } ?? item.containsNewJobs) { return false }
            if recentlyOpenedOnly && !recentIDs.contains(item.id) { return false }
            if let cutoff, item.savedAt < cutoff { return false }
            if let request { return completedSearch == request && matchingSnapshots.contains(item.id) }
            return terms.allSatisfy { item.name.range(of: $0, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
        }
        return order.ordered(matches, pinned: ids, recent: openHistory.ids, stats: snapshotStats)
    }
    var body: some View {
        NavigationStack {
            List {
                let request = jobSearch
                let isSearching = request != nil && request != completedSearch
                let rows = visible
                let ids = pinned
                if managing { ProgressView("Renaming saved search…") }
                if loading { ProgressView("Loading saved searches…") }
                else if snapshots.isEmpty && error.isEmpty { Text("No saved searches yet.").foregroundStyle(.secondary) }
                if !error.isEmpty { Text(error).foregroundStyle(.red) }
                if terms.isEmpty, !pinnedOnly, !newJobsOnly, !recentlyOpenedOnly, recentDays == 0 {
                    let recent = openHistory.ids.compactMap { id in snapshots.first { $0.id == id } }
                    if !recent.isEmpty {
                        Section("Recently opened") {
                            ForEach(recent) { snapshot in
                                Button {
                                    reviewDestination = snapshot.id
                                } label: {
                                    Label {
                                        VStack(alignment: .leading) {
                                            Text(snapshot.name).font(.subheadline.bold()).lineLimit(1)
                                            Text(snapshot.savedAt.formatted(date: .abbreviated, time: .shortened))
                                                .font(.caption).foregroundStyle(.secondary)
                                        }
                                    } icon: {
                                        Image(systemName: "clock.arrow.circlepath")
                                    }
                                }.buttonStyle(.borderless)
                            }
                        }
                    }
                }
                if !snapshots.isEmpty {
                    HStack {
                        if isSearching { ProgressView("Finding saved jobs…") }
                        else { Text("\(rows.count) of \(snapshots.count) searches").font(.subheadline.bold()) }
                        Spacer()
                        Menu {
                            Toggle("Search job titles and employers", isOn: $searchJobs)
                            Toggle("Pinned only", isOn: $pinnedOnly)
                            Toggle("Contains jobs new when saved", isOn: $newJobsOnly)
                            Toggle("Recently opened only", isOn: $recentlyOpenedOnly)
                            if !openHistory.ids.isEmpty {
                                Button("Clear recently opened") { recentOpenedIDs = ""; lastOpenedID = "" }
                            }
                            Picker("Sort by", selection: $order) {
                                ForEach(ArchiveSnapshotOrder.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                            }
                            Picker("Saved within", selection: $recentDays) {
                                Text("Any time").tag(0)
                                Text("Last 7 days").tag(7)
                                Text("Last 30 days").tag(30)
                                Text("Last 90 days").tag(90)
                            }
                        } label: { Label(pinnedOnly ? "Pinned" : (recentlyOpenedOnly ? "Recent" : (newJobsOnly ? "With new jobs" : "View")), systemImage: "line.3.horizontal.decrease.circle") }
                    }
                    .buttonStyle(.borderless)
                    if rows.isEmpty && !isSearching {
                        Text("No matching saved searches").foregroundStyle(.secondary)
                        Button("Clear search and filters") { query = ""; searchJobs = false; pinnedOnly = false; newJobsOnly = false; recentlyOpenedOnly = false; recentDays = 0; order = .newest }
                    }
                }
                ForEach(rows) { snapshot in
                    NavigationLink {
                        SavedSearchDetail(snapshot: snapshot, earlier: snapshots.filter { $0.savedAt < snapshot.savedAt },
                                          archiveTerms: request?.terms ?? [], directory: directory,
                                          onExport: onExport, onSave: archiveSaved, onOpenApplication: onOpenApplication)
                            .onAppear { updateOpenHistory { $0.opened(snapshot.id) } }
                    } label: {
                        VStack(alignment: .leading) {
                            HStack {
                                if ids.contains(snapshot.id) { Image(systemName: "pin.fill").foregroundStyle(.teal).accessibilityLabel("Pinned") }
                                Text(snapshot.name).font(.headline)
                            }
                            let stats = snapshotStats[snapshot.id]
                            Text("\(stats?.total ?? snapshot.jobs.count) jobs · \(snapshot.savedAt.formatted(date: .abbreviated, time: .shortened))").font(.caption).foregroundStyle(.secondary)
                            if let stats, stats.employers > 0 { Text("\(stats.employers) employers").font(.caption).foregroundStyle(.secondary) }
                            if let stats, stats.new > 0 {
                                Label("\(stats.new) new when saved", systemImage: "sparkles")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                    Menu {
                        Button(ids.contains(snapshot.id) ? "Unpin" : "Pin to top") { toggle(snapshot.id) }
                        Button("Rename") {
                            renaming = snapshot
                            renameText = snapshot.name
                            renamePresented = true
                        }
                        Button("Delete", role: .destructive) { removing = snapshot }
                    } label: { Label("Manage \(snapshot.name)", systemImage: "ellipsis.circle") }
                    .disabled(managing)
                }
            }
            .navigationTitle("Saved searches")
            .searchable(text: $query, prompt: searchJobs ? "Find saved job titles or employers" : "Find saved searches")
            .task(id: jobSearch) { await findJobs(jobSearch) }
            .navigationDestination(item: $reviewDestination) { id in
                if let snapshot = snapshots.first(where: { $0.id == id }) {
                    SavedSearchDetail(snapshot: snapshot, earlier: snapshots.filter { $0.savedAt < snapshot.savedAt },
                                      archiveTerms: [], directory: directory, onExport: onExport, onSave: archiveSaved, onOpenApplication: onOpenApplication)
                        .onAppear {
                            updateOpenHistory { $0.opened(id) }
                            if review.opened(id) { onReview() }
                        }
                }
            }
            .alert("Rename saved search", isPresented: $renamePresented) {
                TextField("Name", text: $renameText)
                Button("Save") {
                    if let snapshot = renaming {
                        let title = renameText
                        let location = directory
                        managing = true
                        Task {
                            defer { managing = false }
                            do {
                                let updated = try await Task.detached(priority: .utility) {
                                    try SavedSearchArchive.rename(snapshot, to: title, in: location)
                                }.value
                                if let index = snapshots.firstIndex(where: { $0.id == updated.id }) { snapshots[index] = updated }
                                error = ""
                            } catch { self.error = error.localizedDescription }
                        }
                    }
                    renaming = nil
                }
                Button("Cancel", role: .cancel) { renaming = nil }
            }
            .toolbar { Button("Done") { dismiss() } }
            .confirmationDialog("Delete saved search?", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    if let snapshot = removing {
                        do {
                            try SavedSearchArchive.remove(snapshot, in: directory)
                            snapshots.removeAll { $0.id == snapshot.id }
                            snapshotStats.removeValue(forKey: snapshot.id)
                            updateOpenHistory { $0.remove(snapshot.id) }
                            if pinned.contains(snapshot.id) { toggle(snapshot.id) }
                        }
                        catch { self.error = error.localizedDescription }
                    }
                    removing = nil
                }
                Button("Cancel", role: .cancel) { removing = nil }
            }
            .task {
                defer { loading = false }
                do {
                    let (report, stats) = try await Task.detached(priority: .utility) {
                        let report = try SavedSearchArchive.read(directory, skipUnreadable: true)
                        let counts = Dictionary(report.snapshots.map { ($0.id, ArchiveSnapshotStats($0)) }, uniquingKeysWith: { first, _ in first })
                        return (report, counts)
                    }.value
                    guard !Task.isCancelled else { return }
                    snapshots = report.snapshots
                    snapshotStats = stats
                    if report.skipped == 0 {
                        let available = Set(report.snapshots.map(\.id))
                        updateOpenHistory { $0.retain(available) }
                    }
                    if let id = review.snapshotID, !review.recorded,
                       report.snapshots.contains(where: { $0.id == id }) {
                        reviewDestination = id
                    }
                    if report.skipped > 0 { error = "Unreadable saved searches: \(report.skipped). Original files were kept." }
                }
                catch { self.error = error.localizedDescription }
            }
        }
        #if os(macOS)
        .frame(minWidth: 520, minHeight: 420)
        #endif
    }
}

private struct SavedSearchDetail: View {
    let snapshot: SavedSearchSnapshot
    let earlier: [SavedSearchSnapshot]
    let directory: URL
    let onExport: (Bool) -> Void
    let onSave: (SavedSearchSnapshot) -> Void
    let onOpenApplication: ((Job) -> Void)?
    @AppStorage(ArchiveSnapshotPins.storageKey) private var favorites = Data()
    @State private var creatingShortlist = false
    @State private var shortlistName = ""
    @State private var shortlistJobs: [Job] = []
    @State private var savingShortlist = false
    @State private var savedMessage = ""
    @State private var baseline: UUID?
    @State private var index: JobResultIndex?
    @State private var indexedBaseline: UUID?
    @State private var indexedArchiveTerms: [String] = []
    @State private var archiveTerms: [String]
    @State private var indexedChange = SnapshotChange.added
    @State private var change = SnapshotChange.added
    @State private var order = ListingOrder.original
    @State private var hideClosed = false
    @State private var filters = ResultFilters()
    @State private var newOnly = false
    @State private var previous: [String: Job] = [:]
    @State private var comparisonCounts: SnapshotComparisonCounts?
    @State private var total = 0
    @State private var matches: [Job] = []
    private struct Request: Equatable {
        let baseline: UUID?
        let change: SnapshotChange
        let order: ListingOrder
        let hideClosed: Bool
        let filters: ResultFilters
        let newOnly: Bool
        let query: String
        let archiveTerms: [String]
    }
    @State private var published: Request?
    @State private var document: ResultExportDocument?
    @State private var type: UTType = .commaSeparatedText
    @State private var exporting = false
    @State private var exportingComparison = false
    @State private var preparing = false
    @State private var exportName = ""
    @State private var error = ""
    @State private var query = ""

    init(snapshot: SavedSearchSnapshot, earlier: [SavedSearchSnapshot], archiveTerms: [String], directory: URL,
         onExport: @escaping (Bool) -> Void, onSave: @escaping (SavedSearchSnapshot) -> Void, onOpenApplication: ((Job) -> Void)?) {
        self.snapshot = snapshot
        self.earlier = earlier
        self.directory = directory
        self.onExport = onExport
        self.onSave = onSave
        self.onOpenApplication = onOpenApplication
        _archiveTerms = State(initialValue: archiveTerms)
    }

    private var hasActiveFilters: Bool {
        !normalizedSearchQuerySpacing(query).isEmpty || !archiveTerms.isEmpty
            || newOnly || hideClosed || filters != ResultFilters()
    }

    private func clearFilters() {
        query = ""
        archiveTerms = []
        newOnly = false
        hideClosed = false
        filters = ResultFilters()
    }

    @ViewBuilder private var emptyResults: some View {
        let comparing = baseline != nil
        let sourceHasJobs = comparing ? (comparisonCounts?[change] ?? 1) > 0 : !snapshot.jobs.isEmpty
        let commonJobsAvailable = comparing && change != .retained && (comparisonCounts?[.retained] ?? 0) > 0
        switch archiveEmptyState(comparing: comparing, sourceHasJobs: sourceHasJobs,
                                 hasFilters: hasActiveFilters, canShowCommonJobs: commonJobsAvailable) {
        case .emptySnapshot:
            Text("This snapshot has no saved jobs.").foregroundStyle(.secondary)
        case .emptyComparison:
            Text("No jobs in this comparison category.").foregroundStyle(.secondary)
            Button(hasActiveFilters ? "Leave comparison" : "Show all saved jobs") { baseline = nil }
        case .commonJobsAvailable:
            Text("No jobs in this comparison category.").foregroundStyle(.secondary)
            Button("Show jobs in both searches") { change = .retained }
            Button(hasActiveFilters ? "Leave comparison" : "Show all saved jobs") { baseline = nil }
        case .filteredOut:
            Text("No jobs match these filters.").foregroundStyle(.secondary)
            Button("Clear filters", action: clearFilters)
        }
    }

    private func update(_ request: Request) async {
        do {
            if !request.query.isEmpty { try await Task.sleep(for: .milliseconds(90)) }
            try Task.checkCancellation()
            if index == nil || indexedBaseline != request.baseline || indexedChange != request.change || indexedArchiveTerms != request.archiveTerms {
                let prior = earlier.first { $0.id == request.baseline }
                let current = snapshot
                let existingCounts = indexedBaseline == request.baseline ? comparisonCounts : nil
                let worker = Task.detached(priority: .userInitiated) {
                    let jobs: [Job]
                    if let prior {
                        jobs = current.compare(request.change, since: prior).filter {
                            request.archiveTerms.isEmpty || SavedSearchSnapshot.job($0, matches: request.archiveTerms)
                        }
                    } else {
                        jobs = current.matchingSavedJobs(request.archiveTerms)
                    }
                    var originals: [String: Job] = [:]
                    if let prior, request.change == .updated || request.change == .retained {
                        for job in prior.jobs where originals[job.id] == nil { originals[job.id] = job }
                    }
                    let counts = existingCounts ?? prior.map { current.comparisonCounts(since: $0) }
                    return (jobs, originals, counts)
                }
                let (source, originals, counts) = await withTaskCancellationHandler {
                    await worker.value
                } onCancel: {
                    worker.cancel()
                }
                try Task.checkCancellation()
                index = JobResultIndex(source, profile: nil)
                previous = originals
                comparisonCounts = counts
                total = source.count
                indexedChange = request.change
                indexedBaseline = request.baseline
                indexedArchiveTerms = request.archiveTerms
            }
            guard let index else { return }
            let rows = try await index.results(query: request.query, bestFirst: false, order: request.order, filters: request.filters, newOnly: request.newOnly, hideClosed: request.hideClosed)
            try Task.checkCancellation()
            matches = rows.map(\.job)
            published = request
        } catch is CancellationError {} catch { self.error = error.localizedDescription }
    }
    var body: some View {
        let request = Request(baseline: baseline, change: change, order: order, hideClosed: hideClosed, filters: filters, newOnly: newOnly, query: query,
                              archiveTerms: archiveTerms)
        let jobs = published == request ? matches : []
        List {
            VStack(alignment: .leading, spacing: 2) {
                Label("Saved \(snapshot.savedAt.formatted(date: .abbreviated, time: .shortened))",
                      systemImage: "clock")
                Text("Listings reflect the saved search, not current availability.")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .combine)
            if !earlier.isEmpty {
                Picker("Compare with", selection: $baseline) {
                    Text("All saved jobs").tag(nil as UUID?)
                    ForEach(earlier) { prior in
                        Text("\(prior.name) · \(prior.savedAt.formatted())").tag(Optional(prior.id))
                    }
                }
            }
            if baseline == nil, let comparison = snapshot.suggestedBaseline(from: earlier) {
                Button(comparison.sameName ? "Compare with previous search of the same name" : "Compare with previous search",
                       systemImage: "arrow.left.arrow.right") {
                    change = .added
                    baseline = comparison.snapshot.id
                }
            }
            if baseline != nil {
                let counts = indexedBaseline == baseline ? comparisonCounts : nil
                Picker("Show", selection: $change) {
                    ForEach(SnapshotChange.allCases, id: \.self) { option in
                        Text(counts.map { "\(option.rawValue) (\($0[option]))" } ?? option.rawValue).tag(option)
                    }
                }
                if counts != nil {
                    Text("Counts are before filters. Jobs in both searches include changed listings.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            if !archiveTerms.isEmpty {
                HStack {
                    Label("Job title and employer: \(archiveTerms.joined(separator: " "))", systemImage: "line.3.horizontal.decrease.circle")
                        .font(.subheadline)
                    Spacer(minLength: 8)
                    Button("Clear") { archiveTerms = [] }
                        .buttonStyle(.borderless)
                        .accessibilityLabel("Clear archive job filter")
                }
            }
            HStack {
                SearchShortcutsMenu(query: $query)
                Spacer()
                Menu("Sort & filter") {
                    Picker("Order", selection: $order) {
                        ForEach(ListingOrder.allCases.filter { $0 != .match }, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    PerchResultControls(filters: $filters, newOnly: $newOnly, hideClosed: $hideClosed)
                    Button("Clear filters", action: clearFilters).disabled(!hasActiveFilters)
                }
            }
            if published != request { ProgressView("Filtering saved jobs…") }
            else if jobs.isEmpty { emptyResults }
            if !error.isEmpty { Text(error).foregroundStyle(.red) }
            if published == request { Text("\(jobs.count) of \(total) jobs").font(.caption).foregroundStyle(.secondary) }
            if !savedMessage.isEmpty { Label(savedMessage, systemImage: "checkmark.circle").foregroundStyle(.teal) }
            // Archive selection already removes duplicate IDs. Tie a row to
            // its listing, not its position, when sorting or filtering.
            ForEach(jobs) { job in
                VStack(alignment: .leading, spacing: 4) {
                    if let old = previous[job.id] {
                        ForEach(SavedSearchSnapshot.differences(from: old, to: job), id: \.self) { difference in
                            Label(difference, systemImage: "arrow.left.arrow.right").font(.caption).foregroundStyle(.tint)
                        }
                    }
                    if job.isNew { Label("New when saved", systemImage: "sparkles").font(.caption.bold()).foregroundStyle(.teal) }
                    Text(job.title).font(.headline).accessibilityAddTraits(.isHeader)
                    Text([job.company, job.location, job.pay].filter { !$0.isEmpty }.joined(separator: " · ")).font(.subheadline)
                    if let url = URL(string: job.applyURL), applicationBrowserURLAllowed(url) {
                        #if os(iOS)
                        MobileApplicationLink("Open application", url: url)
                        #else
                        if let onOpenApplication {
                            Button("Open application", systemImage: "safari") { onOpenApplication(job) }
                                .buttonStyle(.borderless)
                        } else {
                            Link("Open application", destination: url)
                        }
                        #endif
                    }
                }
            }
        }
        .task(id: request) { await update(request) }
        .navigationTitle(snapshot.name)
        .searchable(text: $query, prompt: "Search saved jobs")
        .toolbar {
            let pinned = ArchiveSnapshotPins.ids(in: favorites).contains(snapshot.id)
            Button(pinned ? "Unpin this search" : "Pin this search", systemImage: pinned ? "pin.slash" : "pin") {
                favorites = ArchiveSnapshotPins.toggling(snapshot.id, in: favorites)
            }
            Button(savingShortlist ? "Saving…" : "Save as new search", systemImage: "bookmark") {
                shortlistJobs = jobs
                shortlistName = String(snapshot.name.prefix(80)) + " shortlist"
                creatingShortlist = true
            }.disabled(jobs.isEmpty || savingShortlist)
            Menu(preparing ? "Preparing…" : "Export") {
                Menu("All jobs") {
                    Button("CSV") { prepare(.commaSeparatedText, jobs: snapshot.jobs) }
                    Button("JSON") { prepare(.json, jobs: snapshot.jobs) }
                    Button("Plain text") { prepare(.plainText, jobs: snapshot.jobs) }
                }
                if let prior = earlier.first(where: { $0.id == baseline }) {
                    Button("Whole comparison report (text)") { prepareComparisonReport(since: prior) }
                }
                Menu(baseline == nil ? "Filtered jobs" : "Comparison results") {
                    Button("CSV") { prepare(.commaSeparatedText, jobs: jobs, filtered: true) }
                    Button("JSON") { prepare(.json, jobs: jobs, filtered: true) }
                    Button("Plain text") { prepare(.plainText, jobs: jobs, filtered: true) }
                }.disabled(jobs.isEmpty)
            }.disabled(preparing || exporting)
        }
        .alert("Save shown jobs as new search", isPresented: $creatingShortlist) {
            TextField("Search name", text: $shortlistName)
            Button("Save") { saveShortlist() }
                .disabled(shortlistName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            Button("Cancel", role: .cancel) { shortlistJobs = [] }
        } message: {
            Text("Your original saved search won’t change.")
        }
        .fileExporter(isPresented: $exporting, document: document, contentType: type, defaultFilename: exportName) { result in
            switch result {
            case .success: onExport(exportingComparison)
            case .failure(let failure): error = failure.localizedDescription
            }
            document = nil
            exportingComparison = false
        }
    }
    private func saveShortlist() {
        guard !savingShortlist, let shortlist = SavedSearchSnapshot.shortlist(named: shortlistName, from: shortlistJobs) else { return }
        shortlistJobs = []
        savingShortlist = true
        savedMessage = ""
        error = ""
        let location = directory
        Task {
            defer { savingShortlist = false }
            do {
                try await Task.detached(priority: .utility) {
                    try SavedSearchArchive.save(shortlist, in: location)
                }.value
                onSave(shortlist)
                savedMessage = "Saved \(shortlist.jobs.count) jobs to \(shortlist.name)."
            } catch { self.error = error.localizedDescription }
        }
    }

    private func prepareComparisonReport(since earlier: SavedSearchSnapshot) {
        guard !preparing, !exporting else { return }
        preparing = true
        let current = snapshot
        Task {
            defer { preparing = false }
            let data = await Task.detached(priority: .utility) {
                current.comparisonReport(since: earlier)
            }.value
            type = .plainText
            exportName = SearchResultExport.filename(current.name + " comparison report", date: current.savedAt)
            document = ResultExportDocument(data: data)
            exportingComparison = true
            exporting = true
        }
    }

    private func prepare(_ format: UTType, jobs: [Job], filtered: Bool = false) {
        guard !preparing, !exporting else { return }
        preparing = true
        let csv = format == .commaSeparatedText
        let plain = format == .plainText
        let isComparison = filtered && baseline != nil
        let suffix = filtered ? (isComparison ? change.rawValue : "filtered") : "all"
        let name = SearchResultExport.filename(snapshot.name + " " + suffix, date: snapshot.savedAt)
        Task {
            defer { preparing = false }
            do {
                let data = try await Task.detached(priority: .utility) {
                    if csv { return SearchResultExport.csv(jobs) }
                    if plain { return SearchResultExport.text(jobs) }
                    return try SearchResultExport.json(jobs)
                }.value
                type = format
                exportName = name
                document = ResultExportDocument(data: data)
                exportingComparison = isComparison
                exporting = true
            } catch { self.error = error.localizedDescription }
        }
    }
}
