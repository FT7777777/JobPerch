import Foundation

/// Finds files shipped with the app. Inside "JobPerch.app" they live in Contents/Resources/WFHScout_ScoutCore.bundle;
/// in tests they're found through Bundle.module. (Bundle.module alone looks at the app's top level and would crash.)
enum ResourceFiles {
    static func url(_ name: String, _ ext: String) -> URL? {
        #if os(iOS) || os(Linux)
        return Bundle.module.url(forResource: name, withExtension: ext, subdirectory: "Resources")
        #else
        let fm = FileManager.default
        var bases: [URL] = []
        if let r = Bundle.main.resourceURL { bases.append(r.appendingPathComponent("WFHScout_ScoutCore.bundle")) }
        bases.append(Bundle.main.bundleURL.appendingPathComponent("WFHScout_ScoutCore.bundle"))
        if let exe = Bundle.main.executableURL?.deletingLastPathComponent() { bases.append(exe.appendingPathComponent("WFHScout_ScoutCore.bundle")) }
        for b in bases {
            for sub in ["Resources/", "Contents/Resources/Resources/", "Contents/Resources/", ""] {
                let u = b.appendingPathComponent(sub + name + "." + ext)
                if fm.fileExists(atPath: u.path) { return u }
            }
        }
        // Tests and `swift run`: the package build folder.
        for b in Bundle.allBundles where b.bundlePath.hasSuffix("WFHScout_ScoutCore.bundle") {
            if let u = b.url(forResource: name, withExtension: ext, subdirectory: "Resources") { return u }
        }
        let built = Bundle(for: BundleToken.self).bundleURL.deletingLastPathComponent().appendingPathComponent("WFHScout_ScoutCore.bundle")
        for sub in ["Resources/", "Contents/Resources/Resources/"] {
            let u = built.appendingPathComponent(sub + name + "." + ext)
            if fm.fileExists(atPath: u.path) { return u }
        }
        return nil
        #endif
    }
}
private final class BundleToken {}
