import Foundation
import UserNotifications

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

/// Counts always refer to the final deduplicated scan, before display filters.
public struct SearchSummary: Sendable, Equatable {
    public let total: Int
    public let new: Int

    public init?(total: Int, new: Int, stopped: Bool, problemsOnly: Bool) {
        guard !stopped, !problemsOnly, total >= 0, new >= 0, new <= total else { return nil }
        self.total = total
        self.new = new
    }

    public var message: String {
        "\(total.formatted()) \(total == 1 ? "job" : "jobs") found · \(new.formatted()) new"
    }

    public func request(sound: Bool, detail: String? = nil) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = "Search finished"
        content.body = message
        if let detail, !detail.isEmpty { content.body += "\n" + detail }
        if sound { content.sound = .default }
        return UNNotificationRequest(identifier: "search.finished." + UUID().uuidString, content: content, trigger: nil)
    }
}

/// The system suppresses foreground alerts unless the app requests presentation.
public final class SearchNotificationPresenter: NSObject, UNUserNotificationCenterDelegate, @unchecked Sendable {
    public static let shared = SearchNotificationPresenter()
    public func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                       withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        guard notification.request.identifier.hasPrefix("search.finished.") else { completionHandler([]); return }
        completionHandler([.banner, .list, .sound])
    }
}
