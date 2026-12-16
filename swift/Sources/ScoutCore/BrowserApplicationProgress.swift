import Foundation

public enum BrowserApplicationStep: String, CaseIterable, Codable, Identifiable, Sendable {
    case reviewedJob, verifiedEmployer, preparedResume, preparedAnswers, reviewedForm, confirmedSubmission
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .reviewedJob: return "Reviewed job requirements"
        case .verifiedEmployer: return "Checked employer and website"
        case .preparedResume: return "Prepared resume"
        case .preparedAnswers: return "Prepared answers"
        case .reviewedForm: return "Reviewed completed form"
        case .confirmedSubmission: return "Confirmed submission"
        }
    }
}

public struct BrowserApplicationProgress: Codable, Equatable, Sendable {
    public var completed: Set<BrowserApplicationStep>
    public var notes: String
    public var updated: Date
    public init(completed: Set<BrowserApplicationStep> = [], notes: String = "", updated: Date = Date()) {
        self.completed = completed
        self.notes = notes
        self.updated = updated
    }
}

public func boundedBrowserApplicationProgress(_ entries: [String: BrowserApplicationProgress],
                                              limit: Int = 500) -> [String: BrowserApplicationProgress] {
    let sorted = entries.sorted {
        $0.value.updated == $1.value.updated ? $0.key < $1.key : $0.value.updated > $1.value.updated
    }
    return Dictionary(uniqueKeysWithValues: sorted.prefix(max(0, limit)).map { ($0.key, $0.value) })
}
