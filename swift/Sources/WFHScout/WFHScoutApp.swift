import SwiftUI
import ScoutCore

@main
struct WFHScoutApp: App {
    var body: some Scene {
        WindowGroup("WFH Scout") {
            Text("WFH Scout \(AppInfo.version)").padding(40)
        }
    }
}
