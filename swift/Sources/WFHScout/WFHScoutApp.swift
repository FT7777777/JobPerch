import SwiftUI
import ScoutCore

typealias ScoutSettings = ScoutCore.Settings

@main
enum Entry {
    static func main() {
        if CommandLine.arguments.contains("--self-test") {
            // Used by the build: loads the built-in companies and job boards from inside the .app, then exits.
            let dir = FileManager.default.temporaryDirectory.appendingPathComponent("wfh-selftest-\(getpid())")
            let store = Store(dir: dir)
            let boards = builtInSources().count
            print("self-test: \(store.companies.count) companies, \(boards) job boards, version \(AppInfo.version)")
            exit(store.companies.count > 650 && boards >= 11 ? 0 : 1)
        }
        if CommandLine.arguments.contains("--auto-search") {
            MorningSearch.runHeadless()   // started by the morning LaunchAgent: no window
            exit(0)
        }
        WFHScoutApp.main()
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
    func applicationDidFinishLaunching(_ notification: Notification) {
        MainActor.assumeIsolated { _ = SelfInstall.runIfNeeded() }
    }
    func applicationWillTerminate(_ notification: Notification) {
        // Stop any search and write everything to disk before quitting.
        MainActor.assumeIsolated {
            AppModel.current?.scanner.stop()
            AppModel.current?.store.persist()
        }
    }
}

struct WFHScoutApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @State private var model = AppModel()

    var body: some Scene {
        Window("WFH Scout", id: "main") {
            ContentView()
                .environment(model)
                .frame(minWidth: 980, minHeight: 640)
                .modifier(AppLook(s: model.settings))
        }
        .defaultSize(width: 1240, height: 860)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandMenu("Search") {
                Button("Find Remote Jobs") { model.search() }.keyboardShortcut("r").disabled(model.searching)
                Button("Stop Search") { model.stop() }.keyboardShortcut(".").disabled(!model.searching)
                Divider()
                Button("Re-check Companies With Problems") { model.search(problemsOnly: true) }.disabled(model.searching)
                Button("Update Shared Company List") { Task { _ = await Catalog.refresh(model.store, force: true); model.reload() } }
            }
            CommandGroup(after: .appInfo) {
                Button("Check for Updates…") { Task { model.update = await model.updater.check(); if model.update.available { await model.installUpdate() } else { model.show("WFH Scout is up to date (\(AppInfo.version))") } } }
            }
        }
        SwiftUI.Settings {
            SettingsView().environment(model).modifier(AppLook(s: model.settings))
        }
    }
}

func appAccent(_ name: String) -> Color {
    switch name {
    case "blue": return .blue
    case "green": return .green
    case "teal": return .teal
    case "mint": return .mint
    case "cyan": return .cyan
    case "indigo": return .indigo
    default: return Color(red: 0.07, green: 0.58, blue: 0.70)   // "ocean": the icon's blue-green
    }
}

enum SidebarItem: String, CaseIterable, Identifiable {
    case jobs = "Jobs", saved = "Saved", companies = "My Companies", add = "Add Companies", applied = "Applied", achievements = "Achievements", history = "History"
    var id: String { rawValue }
    /// Sidebar sections.
    static let groups: [(title: String, items: [SidebarItem])] = [
        ("Find jobs", [.jobs, .saved]), ("Companies", [.companies, .add]),
        ("Your progress", [.applied, .achievements, .history]),
    ]
    /// One line under the page title saying what the page is for.
    var subtitle: String {
        switch self {
        case .jobs: return "Remote jobs open to you, best first"
        case .saved: return "Jobs to apply to later and favorite companies"
        case .companies: return "Employers checked on every search"
        case .add: return "Add employers by link, list or bookmarks"
        case .applied: return "Track where you applied"
        case .achievements: return "Badges for searching and applying"
        case .history: return "Your last 30 searches"
        }
    }
    /// Name saved in settings for the start page.
    var key: String { String(describing: self) }
    var icon: String {
        switch self {
        case .jobs: return "briefcase"
        case .saved: return "bookmark"
        case .companies: return "building.2"
        case .add: return "plus.rectangle.on.rectangle"
        case .applied: return "checkmark.seal"
        case .achievements: return "trophy"
        case .history: return "clock.arrow.circlepath"
        }
    }
}

struct ContentView: View {
    @Environment(AppModel.self) private var model
    @State private var section: SidebarItem = .jobs
    @State private var startApplied = false

    var body: some View {
        NavigationSplitView {
            List(selection: Binding(get: { section }, set: { section = $0 ?? .jobs })) {
                ForEach(SidebarItem.groups, id: \.title) { g in
                    Section(g.title) {
                        ForEach(g.items) { s in
                            Label(s.rawValue, systemImage: s.icon)
                                .badge(badge(s))
                                .tag(s)
                        }
                    }
                }
            }
            .navigationSplitViewColumnWidth(min: 190, ideal: 210)
            .safeAreaInset(edge: .bottom) { SidebarFooter() }
            .onAppear {
                guard !startApplied else { return }
                startApplied = true
                if let s = SidebarItem.allCases.first(where: { $0.key == model.settings.startPage }) { section = s }
            }
        } detail: {
            Group {
                switch section {
                case .jobs: JobsView()
                case .companies: CompaniesView()
                case .add: AddCompaniesView()
                case .applied: AppliedView()
                case .achievements: AchievementsView()
                case .saved: SavedView()
                case .history: HistoryView(openJobs: { section = .jobs })
                }
            }
            .navigationTitle(section.rawValue)
            .navigationSubtitle(section.subtitle)
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    if model.searching {
                        SearchingToolbarButton()
                    } else {
                        Button { model.search(); section = .jobs } label: { Label("Find Remote Jobs", systemImage: "magnifyingglass") }
                            .buttonStyle(.borderedProminent)
                    }
                }
            }
        }
        .overlay(alignment: .bottom) { ToastView() }
        .background {
            // ⌘1…⌘7 jump between pages.
            ForEach(Array(SidebarItem.allCases.enumerated()), id: \.offset) { i, item in
                Button("") { section = item }.keyboardShortcut(KeyEquivalent(Character("\(i + 1)")), modifiers: .command).hidden()
            }
        }
        .sheet(item: Binding(get: { model.celebrate }, set: { model.celebrate = $0 })) { a in CelebrateView(a: a) }
    }

    private func badge(_ s: SidebarItem) -> Int {
        switch s {
        case .jobs: return model.results.filter(\.isNew).count
        case .applied: return model.state.tracker.count
        case .saved: return model.state.savedJobs.count
        default: return 0
        }
    }
}

struct SidebarFooter: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text("\(model.stats.today)").bold(); Text("today").foregroundStyle(.secondary)
                Text("\(model.stats.week)").bold(); Text("this week").foregroundStyle(.secondary)
            }.font(.caption)
            if model.stats.streak > 1 { Label("\(model.stats.streak)-day streak", systemImage: "flame.fill").font(.caption).foregroundStyle(.orange) }
            Text(model.state.lastScan.map { "Last search " + $0.formatted(date: .abbreviated, time: .shortened) } ?? "Never searched yet")
                .font(.caption2).foregroundStyle(.secondary)
            Text("Version \(AppInfo.version)").font(.caption2).foregroundStyle(.tertiary)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct ToastView: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        if let t = model.toast {
            Text(t)
                .padding(.horizontal, 16).padding(.vertical, 10)
                .glassCard(cornerRadius: 14)
                .padding(.bottom, 18)
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .animation(.spring, value: model.toast)
        }
    }
}

struct CelebrateView: View {
    let a: Achievement
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: a.icon).font(.system(size: 54)).foregroundStyle(LinearGradient(colors: tierColors(a.tier), startPoint: .topLeading, endPoint: .bottomTrailing))
                .symbolEffect(.bounce, value: a.id)
            Text("Achievement unlocked").font(.caption).foregroundStyle(.secondary)
            Text(a.name).font(.title2.bold())
            Text(a.desc).foregroundStyle(.secondary)
            Button("Nice!") { dismiss() }.buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
        }
        .padding(32).frame(width: 320)
    }
}

extension View {
    /// Liquid Glass on macOS 26, a frosted material before that.
    func glassCard(cornerRadius: CGFloat = 16) -> some View { modifier(GlassCard(cornerRadius: cornerRadius)) }
}

struct GlassCard: ViewModifier {
    let cornerRadius: CGFloat
    @Environment(\.solidCards) private var solid
    @ViewBuilder
    func body(content: Content) -> some View {
        if solid {
            content.background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: cornerRadius))
                .overlay(RoundedRectangle(cornerRadius: cornerRadius).strokeBorder(Color.primary.opacity(0.08)))
        } else if #available(macOS 26.0, *) {
            content.glassEffect(.regular, in: .rect(cornerRadius: cornerRadius))
        } else {
            content.background(.regularMaterial, in: RoundedRectangle(cornerRadius: cornerRadius))
        }
    }
}

extension EnvironmentValues {
    @Entry var solidCards: Bool = false
}

/// Text size, light/dark and solid cards from Settings.
struct AppLook: ViewModifier {
    let s: ScoutSettings
    func body(content: Content) -> some View {
        content
            .dynamicTypeSize(s.textSize == "small" ? .small : s.textSize == "large" ? .xLarge : s.textSize == "xlarge" ? .xxxLarge : .large)
            .preferredColorScheme(s.appearance == "light" ? .light : s.appearance == "dark" ? .dark : nil)
            .environment(\.solidCards, s.reduceGlass)
            .tint(appAccent(s.accent))
    }
}

/// While searching, the toolbar shows a spinner and progress; clicking it stops the search.
struct SearchingToolbarButton: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        let p = model.progress
        let pct = p.total > 0 ? Int(Double(p.done) / Double(p.total) * 100) : 0
        Button { model.stop() } label: {
            HStack(spacing: 6) {
                ProgressView().controlSize(.small)
                Text("Searching… \(pct)% · \(p.found) found").monospacedDigit()
                Image(systemName: "stop.fill")
            }
        }
        .help("Searching for remote jobs. Click to stop.")
    }
}
