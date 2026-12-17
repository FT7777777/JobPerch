import Foundation

/// Stable top-N selection without sorting or retaining the entire candidate set.
public func bestJobs(_ jobs: [Job], limit: Int, include: (Job) -> Bool = { _ in true },
                     score: (Job) -> Double) -> [Job] {
    guard limit > 0 else { return [] }
    // Very large goals are better served by the standard stable sort.
    if limit > 32 {
        return Array(jobs.filter(include).map { ($0, score($0)) }.sorted { $0.1 > $1.1 }.prefix(limit).map(\.0))
    }
    var best: [(Job, Double)] = []
    best.reserveCapacity(min(limit, jobs.count))
    for job in jobs where include(job) {
        let value = score(job)
        if best.count == limit, let last = best.last, value <= last.1 { continue }
        // Insert after equal scores to retain input order.
        var low = 0, high = best.count
        while low < high {
            let middle = low + (high - low) / 2
            if value > best[middle].1 { high = middle } else { low = middle + 1 }
        }
        best.insert((job, value), at: low)
        if best.count > limit { best.removeLast() }
    }
    return best.map(\.0)
}

/// Sorted unique suggestions, prepared once per result snapshot, not per keystroke.
public struct JobSuggestionIndex {
    private struct Entry {
        let label: String
        let lower: String
    }
    private let companies: [Entry]
    private let titles: [Entry]

    public init(jobs: [Job]) {
        func entries(_ values: [String]) -> [Entry] {
            Set(values).sorted().map { Entry(label: $0, lower: $0.lowercased()) }
        }
        companies = entries(jobs.map(\.company))
        titles = entries(jobs.map(\.title))
    }

    public func matches(_ query: String, limit: Int = 4) -> (companies: [String], titles: [String]) {
        let term = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard term.count >= 2, limit > 0 else { return ([], []) }
        func find(_ entries: [Entry]) -> [String] {
            var result: [String] = []
            for entry in entries where entry.lower != term && entry.lower.contains(term) {
                result.append(entry.label)
                if result.count == limit { break }
            }
            return result
        }
        return (find(companies), find(titles))
    }
}
