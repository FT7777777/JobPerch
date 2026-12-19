import Foundation

/// Keep result counts and source warnings visible; disclose only exclusion counts.
struct SearchCompletionText: Equatable {
    let headline: String
    let breakdown: String?
    let coverageWarning: String?

    init(_ message: String) {
        let coverageSeparator = " · board coverage incomplete: "
        let regularText: Substring
        if let marker = message.range(of: coverageSeparator),
           marker.lowerBound != message.startIndex,
           !message[marker.upperBound...].trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            regularText = message[..<marker.lowerBound]
            coverageWarning = message[marker.upperBound...].trimmingCharacters(in: .whitespacesAndNewlines)
        } else {
            regularText = message[...]
            coverageWarning = nil
        }

        let separator = " · left out: "
        guard let marker = regularText.range(of: separator),
              marker.lowerBound != regularText.startIndex else {
            headline = String(regularText)
            breakdown = nil
            return
        }
        let tail = regularText[marker.upperBound...]
        let suffix = tail.range(of: " · added ", options: .literal)?.lowerBound ?? regularText.endIndex
        let details = tail[..<suffix].trimmingCharacters(in: .whitespacesAndNewlines)
        headline = String(regularText[..<marker.lowerBound]) + String(regularText[suffix...])
        breakdown = details.isEmpty ? nil : details
    }
}
