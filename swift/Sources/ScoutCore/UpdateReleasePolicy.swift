import Foundation

/// Stable releases only. Reject overflow and malformed versions rather than treating them as zero.
public enum UpdateReleasePolicy {
    public static func components(_ value: String) -> [Int]? {
        let fields = value.split(separator: ".", omittingEmptySubsequences: false)
        guard fields.count == 3 else { return nil }
        let numbers = fields.compactMap { field -> Int? in
            guard !field.isEmpty, field.utf8.allSatisfy({ (48...57).contains($0) }) else { return nil }
            return Int(field)
        }
        return numbers.count == 3 ? numbers : nil
    }

    public static func newer(_ candidate: String, than installed: String) -> Bool {
        guard let a = components(candidate), let b = components(installed) else { return false }
        return b.lexicographicallyPrecedes(a)
    }

    /// Manifest URLs are mutable; immutable assets must match the candidate's tag.
    public static func archiveAllowed(_ value: String, version: String, repositories: [String]) -> Bool {
        guard components(version) != nil, let url = URL(string: value),
              url.scheme == "https", url.user == nil, url.password == nil,
              url.port == nil, url.query == nil, url.fragment == nil,
              url.lastPathComponent == "WFHScout.zip" else { return false }
        let path = url.path.lowercased()
        return repositories.contains { repo in
            let prefix = "/" + repo.lowercased()
            if url.host == "raw.githubusercontent.com" {
                return path == prefix + "/main/dist/wfhscout.zip"
            }
            return url.host == "github.com" && path == prefix + "/releases/download/v" + version + "/wfhscout.zip"
        }
    }

    /// Never downgrade an existing installed app when someone opens an older DMG.
    public static func shouldKeepInstalled(_ installed: String, incoming: String) -> Bool {
        guard components(installed) != nil, components(incoming) != nil else { return true }
        return !newer(incoming, than: installed)
    }
}
