import Foundation

public enum AppInfo {
    public static let version = "2.3.49"
    /// Where updates and the shared company list come from. The repo moved from WFH-Scout to WFHbook in Dec 2026;
    /// both are checked, so copies keep updating whichever address GitHub answers on.
    public static let repo = "FT7777777/WFHbook"
    public static let oldRepo = "FT7777777/WFH-Scout"
    public static let repos = [repo, oldRepo]
    public static let name = "WFHbook"
    /// The app's file name in Applications.
    public static let appFile = "WFHbook.app"
}
