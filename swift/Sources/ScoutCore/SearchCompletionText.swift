import Foundation

/// Hide only the exclusion counts; keep reporting coverage and discovery at a glance.
struct SearchCompletionText: Equatable {
    let headline: String
    let breakdown: String?

    init(_ message: String) {
        let separator = " · left out: "
        guard let marker = message.range(of: separator),
              marker.lowerBound != message.startIndex else {
            headline = message
            breakdown = nil
            return
        }
        let tail = message[marker.upperBound...]
        // The scanner appends these labeled summaries after the exclusion counts.
        let suffix = [" · added ", " · board coverage incomplete: "]
            .compactMap { tail.range(of: $0, options: .literal)?.lowerBound }
            .min() ?? message.endIndex
        let details = tail[..<suffix].trimmingCharacters(in: .whitespacesAndNewlines)
        headline = String(message[..<marker.lowerBound]) + String(message[suffix...])
        breakdown = details.isEmpty ? nil : details
    }
}
