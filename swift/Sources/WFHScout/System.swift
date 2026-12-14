import SwiftUI
import ScoutCore
import CryptoKit
import UserNotifications

struct UpdateInfo: Sendable {
    var available = false
    var latest = ""
    var notes = ""
    var zip = ""
    var sha256 = ""
    var dmg = ""
}

/// Checks the repo for a newer version and installs it in place, then reopens the app.
/// Downloads made by the app itself aren't quarantined, so no "Open Anyway" after the first install.
struct Updater: Sendable {
    var manifestURL: String { "https://raw.githubusercontent.com/\(AppInfo.repo)/main/dist/latest.json" }

    func check() async -> UpdateInfo {
        guard let j = try? await Net.json(manifestURL + "?t=\(Int(Date().timeIntervalSince1970))") else { return UpdateInfo() }
        var u = UpdateInfo()
        u.latest = j["version"].string
        u.notes = j["notes"].string
        u.zip = j["url"].string
        u.sha256 = j["sha256"].string
        u.dmg = j["dmg"].string
        u.available = isNewer(u.latest, than: AppInfo.version) && !u.zip.isEmpty
        return u
    }

    func isNewer(_ a: String, than b: String) -> Bool {
        let x = a.split(separator: ".").map { Int($0) ?? 0 }, y = b.split(separator: ".").map { Int($0) ?? 0 }
        for i in 0..<max(x.count, y.count) {
            let p = i < x.count ? x[i] : 0, q = i < y.count ? y[i] : 0
            if p != q { return p > q }
        }
        return false
    }

    func install(_ u: UpdateInfo) async {
        // Its own session: no size cap and plenty of time on slow connections, tried up to 3 times.
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 60; cfg.timeoutIntervalForResource = 600
        let session = URLSession(configuration: cfg)
        var got: Data?
        for attempt in 0..<3 where got == nil {
            if attempt > 0 { try? await Task.sleep(nanoseconds: 2_000_000_000) }
            if let url = URL(string: u.zip), let res = try? await session.data(from: url), ((res.1 as? HTTPURLResponse)?.statusCode ?? 200) < 400 { got = res.0 }
        }
        guard let data = got else { return }
        if !u.sha256.isEmpty {
            let h = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
            guard h == u.sha256.lowercased() else { return }
        }
        let fm = FileManager.default
        let tmp = fm.temporaryDirectory.appendingPathComponent("wfh-update-\(UUID().uuidString)")
        try? fm.createDirectory(at: tmp, withIntermediateDirectories: true)
        let zip = tmp.appendingPathComponent("WFHScout.zip")
        guard (try? data.write(to: zip)) != nil else { return }
        _ = run("/usr/bin/ditto", ["-x", "-k", zip.path, tmp.path])
        guard let newApp = (try? fm.contentsOfDirectory(at: tmp, includingPropertiesForKeys: nil))?.first(where: { $0.pathExtension == "app" }) else { return }
        let current = URL(fileURLWithPath: Bundle.main.bundlePath)
        let target = current.path.hasPrefix("/Applications/") ? current : URL(fileURLWithPath: "/Applications/WFH Scout.app")
        let old = tmp.appendingPathComponent("old.app")
        if fm.fileExists(atPath: target.path) { try? fm.moveItem(at: target, to: old) }
        do { try fm.moveItem(at: newApp, to: target) } catch {
            if fm.fileExists(atPath: old.path) { try? fm.moveItem(at: old, to: target) }
            return
        }
        _ = run("/usr/bin/xattr", ["-dr", "com.apple.quarantine", target.path])
        await MainActor.run { relaunch(target) }
    }
}

@discardableResult
func run(_ tool: String, _ args: [String]) -> Int32 {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: tool)
    p.arguments = args
    p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice
    do { try p.run(); p.waitUntilExit(); return p.terminationStatus } catch { return -1 }
}

/// Opens the app at `url` a moment after this copy quits.
@MainActor
func relaunch(_ url: URL) {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/bin/sh")
    p.arguments = ["-c", "sleep 0.7; /usr/bin/open \"$0\"", url.path]
    try? p.run()
    NSApp.terminate(nil)
}

/// When opened straight from the DMG or Downloads, copy into Applications and reopen from there.
enum SelfInstall {
    @MainActor
    static func runIfNeeded() -> Bool {
        let path = Bundle.main.bundlePath
        guard !path.hasPrefix("/Applications/") else { cleanup(); return false }
        let fromDisk = path.hasPrefix("/Volumes/") || path.contains("AppTranslocation") || path.contains("/Downloads/") || path.contains("/Desktop/")
        guard fromDisk else { return false }
        let fm = FileManager.default
        let target = "/Applications/WFH Scout.app"
        let trash = fm.temporaryDirectory.appendingPathComponent("old-\(UUID().uuidString).app").path
        if fm.fileExists(atPath: target) { try? fm.moveItem(atPath: target, toPath: trash) }
        guard run("/usr/bin/ditto", [path, target]) == 0 else { return false }
        run("/usr/bin/xattr", ["-dr", "com.apple.quarantine", target])
        relaunch(URL(fileURLWithPath: target))
        return true
    }

    /// Ejects a mounted WFH Scout installer and moves the old "Remote Job Finder" app to the Trash.
    static func cleanup() {
        Task.detached {
            let fm = FileManager.default
            for v in (try? fm.contentsOfDirectory(atPath: "/Volumes")) ?? [] where v.hasPrefix("WFH Scout") || v.hasPrefix("WFH_SCOUT") {
                run("/usr/sbin/diskutil", ["eject", "/Volumes/" + v])
            }
            let old = URL(fileURLWithPath: "/Applications/Remote Job Finder.app")
            if fm.fileExists(atPath: old.path) { try? fm.trashItem(at: old, resultingItemURL: nil) }
        }
    }
}

/// A search each morning even when WFH Scout is closed (a LaunchAgent opens it quietly, searches, notifies and quits).
enum MorningSearch {
    static let label = "com.fahad.wfhscout.autosearch"
    static var plist: URL { FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/LaunchAgents/\(label).plist") }

    static func set(_ time: String) {
        let uid = getuid()
        run("/bin/launchctl", ["bootout", "gui/\(uid)/\(label)"])
        try? FileManager.default.removeItem(at: plist)
        guard time != "off", let colon = time.firstIndex(of: ":"),
              let h = Int(time[..<colon]), let m = Int(time[time.index(after: colon)...]) else { return }
        let exe = "/Applications/WFH Scout.app/Contents/MacOS/WFHScout"
        let dict: [String: Any] = [
            "Label": label, "ProgramArguments": [exe, "--auto-search"],
            "StartCalendarInterval": ["Hour": h, "Minute": m], "RunAtLoad": false,
        ]
        try? FileManager.default.createDirectory(at: plist.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard let d = try? PropertyListSerialization.data(fromPropertyList: dict, format: .xml, options: 0) else { return }
        try? d.write(to: plist)
        run("/bin/launchctl", ["bootstrap", "gui/\(uid)", plist.path])
    }

    /// The quiet search started by the LaunchAgent: search, notify, quit.
    static func runHeadless() {
        let store = Store()
        let scanner = ScoutCore.Scanner(store: store)
        let done = DispatchSemaphore(value: 0)
        scanner.onFinish = { newCount, total, first, _ in
            if store.settings.notify && newCount > 0 {
                let c = UNMutableNotificationContent()
                c.title = "\(newCount) new remote job\(newCount == 1 ? "" : "s")"
                c.body = first.map { "\($0.title) — \($0.company)" } ?? "\(total) jobs in WFH Scout"
                UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: UUID().uuidString, content: c, trigger: nil)) { _ in done.signal() }
            } else { done.signal() }
        }
        Task { _ = await Catalog.refresh(store); scanner.start() }
        _ = done.wait(timeout: .now() + 25 * 60)
        Thread.sleep(forTimeInterval: 1)
    }
}
