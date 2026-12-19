import Foundation

public enum AppInfo {
    // Keep this value aligned with the first bundled changelog entry.
    // Candidate validations use this file to trigger both native build workflows.
    public static let version = "2.5.176"
    public static let name = "JobPerch"
    public static let appFile = name + ".app"
    // Existing installs, launch agents and browser storage share this identity.
    public static let bundleID = "com.fahad.wfhscout"
    public static let dataFolder = "WFH Scout"
    public static let legacyAppFiles = ["WFH Scout.app", "WFHbook.app"]
    /// Move only the bundle supplied by the running app. Never replace a sibling app.
    public static func migrateLegacyBundle(_ source: URL) throws -> URL? {
        guard legacyAppFiles.contains(source.lastPathComponent) else { return nil }
        let destination = source.deletingLastPathComponent().appendingPathComponent(appFile)
        let fm = FileManager.default
        guard !fm.fileExists(atPath: destination.path) else { return nil }
        try fm.moveItem(at: source, to: destination)
        return destination
    }

    public static let repo = "Fahad-Tharani/JobPerch"
    public static let oldRepo = "Fahad-Tharani/WFH-Scout"
    // Both legacy addresses remain available to update and catalog checks.
    public static let repos = [repo, "Fahad-Tharani/WFHbook", oldRepo, "FT7777777/JobPerch", "FT7777777/WFHbook", "FT7777777/WFH-Scout"]
}
