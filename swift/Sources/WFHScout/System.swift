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

/// Checks for a newer version and installs it in place, then reopens the app.
/// Downloads made by the app itself aren't quarantined, so no "Open Anyway" after the first install.
///
/// Safety steps: two places to look for updates (the repo's latest.json, then the GitHub release),
/// up to 3 download tries, a checksum check, a check that the new copy really is the new version,
/// a test run of the new copy before anything is replaced, the previous version kept as a backup,
/// a fallback to ~/Applications if /Applications can't be written, and reopening only after this copy has quit.
struct Updater: Sendable {
    func manifestURL(_ repo: String) -> String { "https://raw.githubusercontent.com/\(repo)/main/dist/latest.json" }
    func releaseAPI(_ repo: String) -> String { "https://api.github.com/repos/\(repo)/releases/latest" }

    func check() async -> UpdateInfo {
        var best = UpdateInfo()
        // The repo's latest.json, at the new address and the old one; the newest wins.
        for repo in AppInfo.repos {
            guard let j = try? await Net.json(manifestURL(repo) + "?t=\(Int(Date().timeIntervalSince1970))") else { continue }
            let v = j["version"].string
            guard !v.isEmpty, !j["url"].string.isEmpty, isNewer(v, than: best.latest.isEmpty ? "0" : best.latest) else { continue }
            best.latest = v; best.notes = j["notes"].string
            best.zip = j["url"].string; best.sha256 = j["sha256"].string; best.dmg = j["dmg"].string
        }
        // The release page is a second source (and can be newer if the first is cached).
        for repo in AppInfo.repos {
            guard let r = try? await Net.json(releaseAPI(repo), headers: ["Accept": "application/vnd.github+json"]) else { continue }
            let v = r["tag_name"].string.trimmingCharacters(in: CharacterSet(charactersIn: "vV"))
            if !v.isEmpty, !v.contains("-"), isNewer(v, than: best.latest.isEmpty ? "0" : best.latest) {
                for a in r["assets"].array where a["name"].string == "WFHScout.zip" {
                    best.latest = v; best.zip = a["browser_download_url"].string
                    best.sha256 = a["digest"].string.replacingOccurrences(of: "sha256:", with: "")
                    best.notes = r["body"].string
                }
            }
        }
        best.available = !best.latest.isEmpty && isNewer(best.latest, than: AppInfo.version) && !best.zip.isEmpty
        return best
    }

    func isNewer(_ a: String, than b: String) -> Bool {
        let x = a.split(separator: ".").map { Int($0) ?? 0 }, y = b.split(separator: ".").map { Int($0) ?? 0 }
        for i in 0..<max(x.count, y.count) {
            let p = i < x.count ? x[i] : 0, q = i < y.count ? y[i] : 0
            if p != q { return p > q }
        }
        return false
    }

    /// Installs the update. Returns nil on success (the app then reopens), or why it didn't install.
    @discardableResult
    func install(_ u: UpdateInfo, log: (@Sendable (String) -> Void)? = nil) async -> String? {
        func fail(_ why: String) -> String { log?("update to \(u.latest) failed: \(why)"); return why }
        // 1. Download (own session: no size cap, long timeout, 3 tries).
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 60; cfg.timeoutIntervalForResource = 600
        let session = URLSession(configuration: cfg)
        var got: Data?
        for attempt in 0..<3 where got == nil {
            if attempt > 0 { try? await Task.sleep(nanoseconds: 3_000_000_000) }
            if let url = URL(string: u.zip), let res = try? await session.data(from: url), ((res.1 as? HTTPURLResponse)?.statusCode ?? 200) < 400, res.0.count > 100_000 { got = res.0 }
        }
        guard let data = got else { return fail("couldn't download it") }
        // 2. Checksum.
        if !u.sha256.isEmpty {
            let h = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
            guard h == u.sha256.lowercased() else { return fail("the download was damaged (checksum didn't match)") }
        }
        // 3. Unpack.
        let fm = FileManager.default
        let tmp = fm.temporaryDirectory.appendingPathComponent("wfh-update-\(UUID().uuidString)")
        try? fm.createDirectory(at: tmp, withIntermediateDirectories: true)
        let zip = tmp.appendingPathComponent("WFHScout.zip")
        guard (try? data.write(to: zip)) != nil else { return fail("couldn't save the download") }
        guard run("/usr/bin/ditto", ["-x", "-k", zip.path, tmp.path]) == 0,
              let newApp = (try? fm.contentsOfDirectory(at: tmp, includingPropertiesForKeys: nil))?.first(where: { $0.pathExtension == "app" })
        else { return fail("couldn't unpack it") }
        // 4. Is it really the new version, and does it start?
        let info = NSDictionary(contentsOf: newApp.appendingPathComponent("Contents/Info.plist"))
        guard info?["CFBundleIdentifier"] as? String == AppInfo.bundleID,
              info?["CFBundleExecutable"] as? String == "WFHScout" else { return fail("unexpected application in update") }
        let v = info?["CFBundleShortVersionString"] as? String ?? ""
        guard !v.isEmpty, v == u.latest, isNewer(v, than: AppInfo.version) else { return fail("the download isn't a newer version (\(v))") }
        let exe = newApp.appendingPathComponent("Contents/MacOS/WFHScout")
        run("/usr/bin/xattr", ["-dr", "com.apple.quarantine", newApp.path])
        guard run(exe.path, ["--self-test"], timeout: 60) == 0 else { return fail("the new version didn't pass its start-up test") }
        // 5. Swap, keeping the old copy as a backup.
        let current = URL(fileURLWithPath: Bundle.main.bundlePath)
        let userApps = fm.homeDirectoryForCurrentUser.appendingPathComponent("Applications")
        let installed = current.path.hasPrefix("/Applications/") || current.path.hasPrefix(userApps.path + "/")
        var target = installed ? current : URL(fileURLWithPath: "/Applications/" + AppInfo.appFile)
        let backupDir = Store.defaultDir().appendingPathComponent("previous-version")
        try? fm.removeItem(at: backupDir)
        try? fm.createDirectory(at: backupDir, withIntermediateDirectories: true)
        let backup = backupDir.appendingPathComponent(AppInfo.appFile)
        if !fm.isWritableFile(atPath: target.deletingLastPathComponent().path) {
            let mine = fm.homeDirectoryForCurrentUser.appendingPathComponent("Applications")
            try? fm.createDirectory(at: mine, withIntermediateDirectories: true)
            target = mine.appendingPathComponent(AppInfo.appFile)
        }
        if fm.fileExists(atPath: target.path) {
            guard Bundle(url: target)?.bundleIdentifier == AppInfo.bundleID else { return fail("another application already uses that name") }
            do { try fm.moveItem(at: target, to: backup) } catch { return fail("couldn't move the current version aside") }
        }
        do { try fm.moveItem(at: newApp, to: target) } catch {
            if fm.fileExists(atPath: backup.path) { try? fm.moveItem(at: backup, to: target) }   // put the old one back
            return fail("couldn't put the new version in place")
        }
        run("/usr/bin/xattr", ["-dr", "com.apple.quarantine", target.path])
        try? fm.removeItem(at: tmp)
        log?("updated from \(AppInfo.version) to \(v)")
        UserDefaults.standard.set(v, forKey: "justUpdatedTo")
        let installedApp = target
        await MainActor.run {
            MorningSearch.repoint(to: installedApp)
            relaunch(installedApp)
        }
        return nil
    }
}

/// Runs a tool and waits for it (optionally giving up after `timeout` seconds).
@discardableResult
func run(_ tool: String, _ args: [String], timeout: Double? = nil) -> Int32 {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: tool)
    p.arguments = args
    p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice
    do { try p.run() } catch { return -1 }
    if let t = timeout {
        let end = Date().addingTimeInterval(t)
        while p.isRunning && Date() < end { usleep(100_000) }
        if p.isRunning { p.terminate(); return -2 }
    } else {
        p.waitUntilExit()
    }
    return p.terminationStatus
}

/// Opens the app at `url` a moment after this copy quits.
@MainActor
func relaunch(_ url: URL) {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/bin/sh")
    // Wait until this copy has really quit (up to 30 s), then open the new one.
    p.arguments = ["-c", "i=0; while kill -0 $1 2>/dev/null && [ $i -lt 150 ]; do sleep 0.2; i=$((i+1)); done; sleep 0.3; /usr/bin/open -n \"$0\"",
                   url.path, String(ProcessInfo.processInfo.processIdentifier)]
    try? p.run()
    NSApp.terminate(nil)
}

/// When opened straight from the DMG or Downloads, copy into Applications and reopen from there.
enum SelfInstall {
    @MainActor
    static func runIfNeeded() -> Bool {
        let path = Bundle.main.bundlePath
        if renameIfNeeded(path) { return true }
        guard !path.hasPrefix("/Applications/") else { cleanup(); return false }
        let fromDisk = path.hasPrefix("/Volumes/") || path.contains("AppTranslocation") || path.contains("/Downloads/") || path.contains("/Desktop/")
        guard fromDisk else { return false }
        let fm = FileManager.default
        let target = "/Applications/" + AppInfo.appFile
        let trash = fm.temporaryDirectory.appendingPathComponent("old-\(UUID().uuidString).app").path
        let existing = fm.fileExists(atPath: target)
        if existing {
            guard Bundle(path: target)?.bundleIdentifier == AppInfo.bundleID,
                  (try? fm.moveItem(atPath: target, toPath: trash)) != nil else { return false }
        }
        guard run("/usr/bin/ditto", [path, target]) == 0 else {
            if existing {
                try? fm.removeItem(atPath: target)
                try? fm.moveItem(atPath: trash, toPath: target)
            }
            return false
        }
        run("/usr/bin/xattr", ["-dr", "com.apple.quarantine", target])
        MorningSearch.repoint(to: URL(fileURLWithPath: target))
        relaunch(URL(fileURLWithPath: target))
        return true
    }

    /// Earlier updaters install under the running bundle name. Move it in place and repoint morning searches.
    @MainActor
    static func renameIfNeeded(_ path: String) -> Bool {
        guard let target = try? AppInfo.migrateLegacyBundle(URL(fileURLWithPath: path)) else { return false }
        MorningSearch.repoint(to: target)
        relaunch(target)
        return true
    }

    /// Eject mounted installers. Never trash another installed app during launch.
    static func cleanup() {
        Task.detached {
            let fm = FileManager.default
            for v in (try? fm.contentsOfDirectory(atPath: "/Volumes")) ?? [] where v.hasPrefix("JobPerch") || v.hasPrefix("WFHbook") || v.hasPrefix("WFH Scout") || v.hasPrefix("WFH_SCOUT") {
                run("/usr/sbin/diskutil", ["eject", "/Volumes/" + v])
            }

        }
    }
}

/// A search each morning even when JobPerch is closed (a LaunchAgent opens it quietly, searches, notifies and quits).
enum MorningSearch {
    static let label = "com.fahad.wfhscout.autosearch"
    static var plist: URL { FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/LaunchAgents/\(label).plist") }

    /// After the app moves (the JobPerch rename), points an existing morning search at its new place.
    static func repoint(to app: URL) {
        guard let d = try? Data(contentsOf: plist),
              var dict = (try? PropertyListSerialization.propertyList(from: d, format: nil)) as? [String: Any],
              var args = dict["ProgramArguments"] as? [String], !args.isEmpty else { return }
        args[0] = app.appendingPathComponent("Contents/MacOS/WFHScout").path
        dict["ProgramArguments"] = args
        guard let out = try? PropertyListSerialization.data(fromPropertyList: dict, format: .xml, options: 0) else { return }
        let uid = getuid()
        guard (try? out.write(to: plist, options: .atomic)) != nil else { return }
        run("/bin/launchctl", ["bootout", "gui/\(uid)/\(label)"])
        run("/bin/launchctl", ["bootstrap", "gui/\(uid)", plist.path])
    }

    static func set(_ time: String) {
        let uid = getuid()
        run("/bin/launchctl", ["bootout", "gui/\(uid)/\(label)"])
        try? FileManager.default.removeItem(at: plist)
        guard time != "off", let colon = time.firstIndex(of: ":"),
              let h = Int(time[..<colon]), let m = Int(time[time.index(after: colon)...]) else { return }
        let exe = Bundle.main.bundlePath.hasPrefix("/Applications/") || Bundle.main.bundlePath.contains("/Applications/")
            ? Bundle.main.bundlePath + "/Contents/MacOS/WFHScout" : "/Applications/" + AppInfo.appFile + "/Contents/MacOS/WFHScout"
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
                c.body = first.map { "\($0.title) — \($0.company)" } ?? "\(total) jobs in JobPerch"
                UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: UUID().uuidString, content: c, trigger: nil)) { _ in done.signal() }
            } else { done.signal() }
        }
        Task { _ = await Catalog.refresh(store); scanner.start() }
        _ = done.wait(timeout: .now() + 25 * 60)
        Thread.sleep(forTimeInterval: 1)
    }
}
