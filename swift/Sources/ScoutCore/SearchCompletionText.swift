import Foundation

/// Extract only the scanner's labeled breakdown; keep all other messages intact.
struct SearchCompletionText: Equatable {
    let headline: String
    let breakdown: String?

    init(_ message: String) {
        let separator = " · left out: "
        if let marker = message.range(of: separator),
           marker.lowerBound != message.startIndex,
           marker.upperBound != message.endIndex {
            headline = String(message[..<marker.lowerBound])
            breakdown = String(message[marker.upperBound...])
        } else {
            headline = message
            breakdown = nil
        }
    }
}
