import SwiftUI
import AppKit
import Darwin
import ScoutCore

typealias ScoutSettings = ScoutCore.Settings

@main
enum Entry {
    static func main() {
        switch AppLaunchMode(arguments: Array(CommandLine.arguments.dropFirst())) {
        case .selfTest:
            // Used by the build: loads the built-in companies and job boards from inside the .app, then exits.
            let dir = FileManager.default.temporaryDirectory.appendingPathComponent("wfh-selftest-\(getpid())")
            let store = Store(dir: dir)
            let boards = builtInSources().count
            print("self-test: \(store.companies.count) companies, \(boards) job boards, version \(AppInfo.version)")
            exit(store.companies.count > 1000 && boards >= 17 ? 0 : 1)
        case .windowTest:
            UITest.on = true
        case .automaticSearch:
            MorningSearch.runHeadless()   // started by the morning LaunchAgent: no window
            exit(0)
        case .conflictingModes:
            print("Choose only one of --self-test, --ui-test or --auto-search.")
            exit(2)
        case .interactive:
            break
        }
        // A direct executable launch or an old installer can bypass Launch
        // Services' normal single-instance behavior. Lock before loading Store.
        if !UITest.on {
            let dir = Store.defaultDir()
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let lock = Darwin.open(dir.appendingPathComponent("gui-instance.lock").path, O_CREAT | O_RDWR, S_IRUSR | S_IWUSR)
            if lock >= 0 && flock(lock, LOCK_EX | LOCK_NB) != 0 {
                Darwin.close(lock)
                activateExisting()
                exit(0)
            }
            // Keep the descriptor alive until process exit; the kernel releases
            // it even after a crash. Never delete the lock file during launch.
        }
        WFHScoutApp.main()
    }

    private static func activateExisting() {
        let pid = ProcessInfo.processInfo.processIdentifier
        if let app = NSRunningApplication.runningApplications(withBundleIdentifier: AppInfo.bundleID)
            .first(where: { $0.processIdentifier != pid && !$0.isTerminated }) {
            app.activate(options: [])
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
    func applicationDidFinishLaunching(_ notification: Notification) {
        if UITest.on { return }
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
        Window("JobPerch", id: "main") {
            ContentView()
                .environment(model)
                .frame(minWidth: 980, minHeight: 640)
                .modifier(AppLook(s: model.settings))
        }
        .defaultSize(width: 1240, height: 860)
        // The page's name is shown as a large heading in the window instead of small text in the title bar.
        .windowToolbarStyle(.unified(showsTitle: false))
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandMenu("Search") {
                Button(model.settings.searchButtonTitle) { model.search() }.keyboardShortcut("r").disabled(model.searching)
                Button("Stop Search") { model.stop() }.keyboardShortcut(".").disabled(!model.searching)
                Divider()
                Button("Re-check Companies With Problems") { model.search(problemsOnly: true) }.disabled(model.searching)
                Button(model.state.resumeName.isEmpty ? "Add Your Resume…" : "Replace Your Resume…") { model.pickingResume = true }
                    .keyboardShortcut("u", modifiers: [.command, .shift])
                Button("Your Week…") { model.page = .applied; model.showWeek = true }
                Button("Job Market Insights…") { model.page = .jobs; model.showInsights = true }
                Button("Typing & 10-Key Test…") { model.showTypingTest = true }
                Button("Check a Job for Scams…") { model.page = .check }.keyboardShortcut("k", modifiers: [.command, .shift])
                Button("Update Shared Company List") { Task { _ = await Catalog.refresh(model.store, force: true); model.reload() } }
            }
            CommandMenu("Go") {
                ForEach(Array(PerchPage.groups.enumerated()), id: \.offset) { group in
                    if group.offset > 0 { Divider() }
                    ForEach(group.element.items) { item in
                        Button(item.navigationTitle) { model.page = item }
                    }
                }
            }
            CommandGroup(replacing: .help) {
                Button("What's New in JobPerch…") { model.openWhatsNew() }
            }
            CommandGroup(after: .appInfo) {
                Button("Check for Updates…") { Task { await model.checkForUpdatesManually() } }.disabled(model.updateBusy)
            }
        }
        SwiftUI.Settings {
            SettingsView().environment(model).modifier(AppLook(s: model.settings))
        }
    }
}

typealias SidebarItem = PerchPage

/// Use one compact row when there is room; wrap the contextual title at narrow widths.
struct PageHeader: View {
    let item: SidebarItem

    var body: some View {
        let f: CGFloat = TextScale.factor
        HStack(alignment: .center, spacing: 7) {
            Image(systemName: item.icon)
                .font(.system(size: 12 * f, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 23 * f, height: 23 * f)
                .background(item.color.gradient, in: RoundedRectangle(cornerRadius: 6 * f))
                .accessibilityHidden(true)
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    title
                    subtitle
                }
                .fixedSize(horizontal: true, vertical: false)
                VStack(alignment: .leading, spacing: 1) {
                    title
                    subtitle
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16).padding(.vertical, 3)
    }

    private var title: some View {
        Text(item.navigationTitle).font(.system(size: 16 * TextScale.factor, weight: .bold)).accessibilityAddTraits(.isHeader)
    }

    private var subtitle: some View {
        Text(item.subtitle).font(.sCaption).foregroundStyle(.secondary)
    }
}

/// Big, easy-to-click sidebar rows: the icon in a colored rounded square, like System Settings.
struct SidebarRow: View {
    let item: SidebarItem
    @Environment(AppModel.self) private var model
    var body: some View {
        let f: CGFloat = TextScale.factor
        let side: CGFloat = 30 * f
        HStack(spacing: 12) {
            Image(systemName: item.icon)
                .font(.system(size: 15 * f, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: side, height: side)
                .background(item.color.gradient, in: RoundedRectangle(cornerRadius: 8 * f))
            Text(item.navigationTitle).font(.sTitle3.weight(model.page.sidebarParent == item ? .semibold : .medium))
        }
        .padding(.vertical, 5)
    }
}

struct ContentView: View {
    @Environment(AppModel.self) private var model
    @State private var startApplied = false
    @State private var headerVisible = true
    @State private var pullProgress = 0.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        NavigationSplitView {
            sidebar
        } detail: {
            // A page's ideal height must not resize the split view or its sidebar.
            GeometryReader { bounds in
                detail.frame(width: bounds.size.width, height: bounds.size.height, alignment: .topLeading)
            }
        }
        .modifier(WindowOverlays())
        .modifier(ResumeDropping())
        .modifier(WindowSheets())
        .modifier(MoreWindowSheets())
    }

    private var sidebar: some View {
        // Keep the footer out of the scroll view and its changing content insets.
        VStack(spacing: 0) {
            sidebarList.frame(maxWidth: .infinity, maxHeight: .infinity)
            if !model.openApplicationJobs.isEmpty {
                ApplicationWindowMenu()
                    .padding(.horizontal, 12)
                    .padding(.bottom, 8)
            }
            SidebarFooter()
                .fixedSize(horizontal: false, vertical: true)
                .layoutPriority(1)
                .transaction { $0.animation = nil }
        }
        .navigationSplitViewColumnWidth(min: 240, ideal: 280)
    }

    private var sidebarList: some View {
        List(selection: Binding(get: { model.page.sidebarParent }, set: { if let selection = $0 { model.page = selection } })) {
            ForEach(SidebarItem.groups, id: \.title) { g in
                Section {
                    ForEach(g.items) { s in
                        SidebarRow(item: s).badge(badge(s)).tag(s)
                    }
                } header: {
                    Text(g.title).font(.sCallout.bold())
                }
            }
        }
        .environment(\.sidebarRowSize, .large)
        .onAppear {
            guard !startApplied else { return }
            startApplied = true
            if UITest.on { Task { await UITest.run(model) }; return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { model.showWhatsNewIfUpdated() }
        }
    }

    private var detail: some View {
        VStack(spacing: 0) {
            if headerVisible || !model.settings.autoHidePageHeader {
                PageHeader(item: model.page)
                    .transition(reduceMotion ? .identity : .offset(y: -16).combined(with: .opacity))
                    .zIndex(1)
            }
            if model.searching {
                SearchProgressPanel(progress: model.progress, stop: { model.stop() })
                    .padding(.horizontal, 20)
                    .padding(.vertical, 8)
            }
            pageContent
                .scrollBounceBehavior(model.page == .jobs && model.settings.pullSearchSensitivity != .off ? .always : .basedOnSize, axes: .vertical)
                .overlay(alignment: .top) {
                    if model.page == .jobs && pullProgress > 0 && !model.searching && model.settings.pullSearchSensitivity != .off {
                        PullSearchIndicator(progress: pullProgress)
                            .padding(.top, 10)
                            .transition(reduceMotion ? .identity : .offset(y: -12).combined(with: .opacity))
                            .allowsHitTesting(false)
                            .zIndex(2)
                    }
                }
                .background {
                    PageScrollMonitor(
                        pullEnabled: model.page == .jobs && !model.searching && model.viewingHistory == nil && model.settings.pullSearchSensitivity != .off,
                        pullSensitivity: model.settings.pullSearchSensitivity,
                        onPull: { progress in
                            // The monitor already quantizes updates before crossing into SwiftUI.
                            let stepped = progress
                            guard stepped != pullProgress else { return }
                            if stepped == 0 || pullProgress == 0 {
                                withAnimation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.78)) {
                                    pullProgress = stepped
                                }
                            } else {
                                pullProgress = stepped
                            }
                        },
                        onRefresh: {
                            guard model.page == .jobs, !model.searching, model.viewingHistory == nil,
                                  model.settings.pullSearchSensitivity != .off else { return }
                            model.search()
                        }
                    ) { show in
                        guard model.settings.autoHidePageHeader, show != headerVisible else { return }
                        withAnimation(reduceMotion ? nil : .spring(response: 0.34, dampingFraction: 0.73)) {
                            headerVisible = show
                        }
                    }
                    .id(model.page)
                }
        }
        .onChange(of: model.page) { _, _ in
            // A new destination always starts with its own visible title.
            headerVisible = true
            pullProgress = 0
        }
        .onChange(of: model.searching) { _, _ in pullProgress = 0 }
        .onChange(of: model.settings.pullSearchSensitivity) { _, _ in pullProgress = 0 }
        .onChange(of: model.settings.autoHidePageHeader) { _, _ in headerVisible = true }
        .onChange(of: model.viewingHistory?.id) { _, _ in pullProgress = 0 }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
        .background { AppBackdrop() }
        .navigationTitle(model.page.navigationTitle)
        .navigationSubtitle("")
    }

    private var pageContent: some View {
        Group {
            switch model.page {
            case .jobs: JobsView()
            case .companies: CompaniesView()
            case .add: AddCompaniesView()
            case .applied: AppliedView()
            case .achievements: AchievementsView()
            case .saved: SavedView()
            case .sites: JobSitesView()
            case .history: HistoryView(openJobs: { model.page = .jobs })
            case .check: CheckJobView()
            case .today: TodayView()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func badge(_ s: SidebarItem) -> Int {
        switch s {
        case .jobs: return model.results.filter(\.isNew).count
        case .applied: return model.followUps.count   // applications waiting for a follow-up
        case .saved: return model.state.savedJobs.count
        default: return 0
        }
    }
}

struct SidebarFooter: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        let stats = model.stats
        let resume = model.state.resumeName
        VStack(alignment: .leading, spacing: 9) {
            Button { model.page = .today } label: {
                PerchProgressSummary(today: stats.today, week: stats.week, goal: model.settings.dailyGoal, streak: stats.streak)
                    .padding(.vertical, 3).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Open Today to review your plan and upcoming interviews")
            Divider()
            HStack(spacing: 8) {
                Button { model.pickingResume = true } label: {
                    Label(resume.isEmpty ? "Add résumé" : resume, systemImage: resume.isEmpty ? "doc.badge.plus" : "doc.text.fill")
                        .lineLimit(1).truncationMode(.middle).font(.sCallout.weight(.semibold))
                }
                .buttonStyle(.borderless)
                .help(resume.isEmpty ? "Choose a résumé file or drop it onto the window" : "Replace \(resume) · \(model.state.resumeSkills.count) skills")
                Spacer(minLength: 0)
                SettingsLink { Label("Settings", systemImage: "gearshape").labelStyle(.iconOnly).frame(width: 24, height: 24) }
                    .buttonStyle(.borderless).help("Open JobPerch settings")
            }
            HStack(spacing: 6) {
                Button { model.page = .history } label: {
                    HStack(spacing: 5) {
                        Image(systemName: model.progress.running ? "magnifyingglass" : "clock.arrow.circlepath")
                        if model.progress.running { Text("Searching…") }
                        else if let date = model.state.lastScan { Text(date, format: .relative(presentation: .numeric, unitsStyle: .abbreviated)) }
                        else { Text("History") }
                    }.lineLimit(1).frame(minHeight: 18)
                }.buttonStyle(.plain)
                .help(model.state.lastScan.map { "Last search \($0.formatted()). Open search history." } ?? "Open search history")
                .accessibilityLabel("Search history")
                Spacer(minLength: 0)
                Text("v\(AppInfo.version)").fixedSize().help("JobPerch \(AppInfo.version)")
            }.font(.sCaption).foregroundStyle(.secondary)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(cornerRadius: 16)
        .padding(.horizontal, 10).padding(.bottom, 10)
    }
}

struct ToastView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        Group {
            if let t = model.toast {
                HStack(spacing: 12) {
                    Image(systemName: model.toastUndo == nil ? "info.circle" : "arrow.uturn.backward.circle")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(Color.accentColor)
                        .frame(width: 34, height: 34)
                        .background(Color.accentColor.opacity(0.13), in: RoundedRectangle(cornerRadius: 10))
                        .accessibilityHidden(true)
                    Text(t).font(.sCallout.weight(.medium)).fixedSize(horizontal: false, vertical: true)
                    if model.toastUndo != nil {
                        Button("Undo") { model.undoLast() }
                            .buttonStyle(.borderedProminent).controlSize(.small)
                            .keyboardShortcut("z", modifiers: .command)
                    }
                }
                .padding(12)
                .frame(maxWidth: 560)
                .modernPanel(tint: .accentColor)
                .padding(.horizontal, 18).padding(.bottom, 18)
                .transition(reduceMotion ? .identity : .move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(reduceMotion ? nil : .spring(response: 0.34, dampingFraction: 0.76), value: model.toast)
    }
}

struct CelebrateView: View {
    let a: Achievement
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        VStack(spacing: 14) {
            ZStack {
                Circle().fill(LinearGradient(colors: tierColors(a.tier), startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 96, height: 96).shadow(color: .black.opacity(0.2), radius: 10, y: 4)
                Image(systemName: a.icon).font(.system(size: 44, weight: .semibold)).foregroundStyle(.white)
                    .symbolEffect(.bounce, value: a.id)
            }
            Text(a.id == overallBadgeID ? "Hall of Fame: you did it all!" : isCompletionBadge(a.id) ? "Category complete!" : "Achievement unlocked").font(.sCaption.bold()).foregroundStyle(.secondary).textCase(.uppercase)
            Text(a.name).font(.sTitle.bold())
            Text(a.desc).foregroundStyle(.secondary).multilineTextAlignment(.center)
            Button(a.id == overallBadgeID ? "Legendary!" : isCompletionBadge(a.id) ? "Awesome!" : "Nice!") { dismiss() }.buttonStyle(.borderedProminent).controlSize(.large).keyboardShortcut(.defaultAction)
        }
        .padding(36).frame(width: 360)
        .overlay { if !UITest.lowGraphics { ConfettiView().allowsHitTesting(false) } }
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
        } else {
            glass(content)
        }
    }

    /// Liquid Glass when built with Xcode 26 and running on macOS 26; a frosted material otherwise.
    /// (The check lets older Xcode versions build the app too, so any free GitHub Mac can make a release.)
    @ViewBuilder
    private func glass(_ content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            content.glassEffect(.regular, in: .rect(cornerRadius: cornerRadius))
        } else {
            content.background(.regularMaterial, in: RoundedRectangle(cornerRadius: cornerRadius))
        }
        #else
        content.background(.regularMaterial, in: RoundedRectangle(cornerRadius: cornerRadius))
        #endif
    }
}

extension EnvironmentValues {
    @Entry var solidCards: Bool = false
}

/// Text size, light/dark and solid cards from Settings.
struct AppLook: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var scheme
    let s: ScoutSettings
    func body(content: Content) -> some View {
        let override = perchAppearanceScheme(s.appearance, forceDark: s.backdrop == "midnight")
        let accent = appAccent(s.accent, scheme: override ?? scheme)
        content
            .font(.sBody)                       // text without its own style
            .id(TextScale.set(s.textSize))      // redraw everything when the size changes
            // Midnight black is always dark, so text stays light on black.
            .preferredColorScheme(override)
            .environment(\.solidCards, s.reduceGlass || reduceTransparency || UITest.lowGraphics)
            .accentColor(accent)
            .tint(accent)
    }
}

struct SearchingToolbarButton: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        Button { model.stop() } label: { Label("Stop search", systemImage: "stop.fill") }
            .help("Stop the current search.")
    }
}

/// A short burst of falling confetti in blues and greens.
struct ConfettiView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var active = true
    @State private var start = Date()
    private let pieces: [(x: Double, speed: Double, drift: Double, size: Double, hue: Double, spin: Double)] = (0..<70).map { _ in
        (Double.random(in: 0...1), Double.random(in: 0.35...0.8), Double.random(in: -0.15...0.15), Double.random(in: 5...10),
         Double.random(in: 0.28...0.62), Double.random(in: -6...6))
    }
    var body: some View {
        TimelineView(.animation(paused: !active || reduceMotion)) { tl in
            let t = tl.date.timeIntervalSince(start)
            Canvas { ctx, size in
                guard active, !reduceMotion, t < 3.5 else { return }
                for p in pieces {
                    let y = -20 + t * p.speed * size.height
                    let x = p.x * size.width + sin(t * 3 + p.spin) * 14 + p.drift * t * size.width
                    var c = ctx
                    c.translateBy(x: x, y: y)
                    c.rotate(by: .radians(t * p.spin))
                    c.opacity = max(0, 1 - t / 3.5)
                    c.fill(Path(roundedRect: CGRect(x: -p.size / 2, y: -p.size / 4, width: p.size, height: p.size / 2), cornerRadius: 1.5),
                           with: .color(Color(hue: p.hue, saturation: 0.75, brightness: 0.9)))
                }
            }
        }
        .task {
            do { try await Task.sleep(for: .seconds(3.5)); active = false } catch {}
        }
    }
}

/// A soft blue-green wash behind every page, so the glass cards have color to pick up.
struct AppBackdrop: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    @Environment(\.solidCards) private var solid
    var body: some View {
        if solid { Color.clear } else if model.settings.backdrop == "soft" {
            let o = scheme == .dark ? 0.22 : 0.14
            LinearGradient(colors: [Color.blue.opacity(o), Color.teal.opacity(o * 0.6), Color.green.opacity(o)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
                .ignoresSafeArea()
        } else if model.settings.backdrop == "midnight" {
            // Midnight black: pure black in dark mode (a deep charcoal in light mode, so text stays readable).
            (scheme == .dark ? Color.black : Color(red: 0.16, green: 0.17, blue: 0.19))
                .ignoresSafeArea()
        } else if scheme == .dark {
            // Deep ocean: very dark navy to dark teal, with faint glows so the glass has something to catch.
            ZStack {
                LinearGradient(colors: [Color(red: 0.01, green: 0.025, blue: 0.06), Color(red: 0.01, green: 0.045, blue: 0.07), Color(red: 0.01, green: 0.06, blue: 0.055)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                RadialGradient(colors: [Color.blue.opacity(0.16), .clear], center: .topTrailing, startRadius: 0, endRadius: 560)
                RadialGradient(colors: [Color.green.opacity(0.08), .clear], center: .bottomLeading, startRadius: 0, endRadius: 520)
            }
            .ignoresSafeArea()
        } else {
            ZStack {
                LinearGradient(colors: [Color(red: 0.13, green: 0.25, blue: 0.45).opacity(0.55), Color.teal.opacity(0.34), Color(red: 0.05, green: 0.35, blue: 0.25).opacity(0.42)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                RadialGradient(colors: [Color.blue.opacity(0.22), .clear], center: .topTrailing, startRadius: 0, endRadius: 520)
            }
            .ignoresSafeArea()
        }
    }
}

/// A color for each job type, used on tags and section headers.
func categoryColor(_ c: String) -> Color {
    switch c {
    case Cat.callCenter: return .blue
    case Cat.chat: return .cyan
    case Cat.service: return .teal
    case Cat.data: return .indigo
    case Cat.health, Cat.clinical: return .green
    case Cat.insClaim: return .mint
    case Cat.finance, Cat.accounting: return Color(red: 0.1, green: 0.55, blue: 0.4)
    case Cat.sales, Cat.marketing: return .orange
    case Cat.it, Cat.tech, Cat.ai: return Color(red: 0.25, green: 0.4, blue: 0.85)
    case Cat.education, Cat.translation, Cat.writing: return Color(red: 0.75, green: 0.55, blue: 0.1)
    default: return .gray
    }
}

/// Text sizes that really change with Settings › Appearance › Text size. (macOS ignores iPhone-style Dynamic Type,
/// so the app's text styles are sized here: Normal is a little bigger than the Mac's standard 13 pt for easier reading.)
enum TextScale {
    nonisolated(unsafe) static var factor: CGFloat = 1.15
    /// Sets the size for a setting and returns it (used as a view id, so the window redraws when it changes).
    @discardableResult static func set(_ setting: String) -> String {
        factor = ["small": 1.0, "normal": 1.15, "large": 1.3, "xlarge": 1.5][setting] ?? 1.15
        return setting
    }
}

extension Font {
    private static func scaled(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: (size * TextScale.factor * 2).rounded() / 2, weight: weight)
    }
    static var sLargeTitle: Font { scaled(26) }
    static var sTitle: Font { scaled(22) }
    static var sTitle2: Font { scaled(17) }
    static var sTitle3: Font { scaled(15) }
    static var sHeadline: Font { scaled(13, .semibold) }
    static var sBody: Font { scaled(13) }
    static var sCallout: Font { scaled(12) }
    static var sSubheadline: Font { scaled(11.5) }
    static var sFootnote: Font { scaled(11) }
    /// Captions are a little larger than the Mac's 10 pt: small grey text is the hardest to read.
    static var sCaption: Font { scaled(10.5) }
    static var sCaption2: Font { scaled(10) }
}

/// "Did you apply?" after you come back from an application, so it's tracked (and timed) without remembering to.
struct ApplyCheckBanner: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        if let j = model.pendingApply, !model.isApplied(j), !model.applyModeOpen {
            let mins = model.applyStarted[j.id].map { max(1, Int((Date().timeIntervalSince($0) / 60).rounded(.up))) }
            HStack(spacing: 12) {
                Image(systemName: "questionmark.bubble.fill").font(.sTitle2).foregroundStyle(.teal)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Did you apply to \(j.title) at \(j.company)?").font(.sHeadline).lineLimit(2)
                    if let m = mins, m <= 180 { Text("It's been about \(durationText(m)) since you opened it.").font(.sCaption).foregroundStyle(.secondary) }
                }
                Spacer(minLength: 8)
                Button { model.answerPendingApply("yes") } label: { Label("Yes, mark applied", systemImage: "checkmark.circle.fill") }
                    .buttonStyle(.borderedProminent).tint(.green).controlSize(.large)
                Button("Not yet") { model.answerPendingApply("later") }.controlSize(.large)
                    .help("Ask me again next time I come back")
                Button("I skipped it") { model.answerPendingApply("skip") }.controlSize(.large)
            }
            .padding(14)
            .glassCard(cornerRadius: 14)
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Color.teal.opacity(0.5), lineWidth: 1.5))
            .frame(maxWidth: 760)
            .padding(.top, 12).padding(.horizontal, 20)
            .transition(.move(edge: .top).combined(with: .opacity))
        }
    }
}

/// A new achievement sliding in at the top right, game style. Several show one after another; each leaves on its own.
struct AchievementPopup: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        if let a = model.achievementPopups.first {
            let more = model.achievementPopups.count - 1 + model.extraPopups
            HStack(spacing: 12) {
                ZStack {
                    Circle().fill(LinearGradient(colors: tierColors(a.tier), startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 48, height: 48).shadow(color: .black.opacity(0.25), radius: 6, y: 2)
                    Image(systemName: a.icon).font(.system(size: 22, weight: .semibold)).foregroundStyle(.white)
                        .symbolEffect(.bounce, value: a.id)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(more > 0 ? "🏆 \(more + 1) achievements unlocked" : "🏆 Achievement unlocked").font(.sCaption.bold()).foregroundStyle(.yellow).textCase(.uppercase)
                    Text(a.name).font(.sHeadline)
                    Text(a.desc).font(.sCaption).foregroundStyle(.secondary).lineLimit(2)
                    if more > 0 { Text("Click to see them all").font(.sCaption2.bold()).foregroundStyle(.secondary) }
                }
                .frame(maxWidth: 260, alignment: .leading)
            }
            .padding(14)
            .glassCard(cornerRadius: 16)
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(LinearGradient(colors: tierColors(a.tier), startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 2))
            .padding(.top, 14).padding(.trailing, 18)
            .id(a.id)
            .transition(.move(edge: .trailing).combined(with: .opacity))
            .onTapGesture {
                model.page = .achievements
                withAnimation { model.achievementPopups.removeAll(); model.extraPopups = 0 }
            }
            .help("Click to see your achievements")
            .task(id: a.id) {
                try? await Task.sleep(nanoseconds: 4_000_000_000)
                guard !Task.isCancelled else { return }
                withAnimation(.easeIn(duration: 0.3)) {
                    if !model.achievementPopups.isEmpty { model.achievementPopups.removeFirst() }
                    if model.achievementPopups.isEmpty { model.extraPopups = 0 }
                }
            }
        }
    }
}

/// What changed in recent updates, so new features don't go unnoticed.
struct WhatsNewView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("What's new in JobPerch").font(.sLargeTitle.bold())
                    Text("You're on version \(AppInfo.version)").font(.sCallout).foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding(24)
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    ForEach(model.whatsNew) { r in
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(alignment: .firstTextBaseline) {
                                Text(r.version).font(.sTitle2.bold())
                                Text(r.date).font(.sCallout).foregroundStyle(.secondary)
                            }
                            ForEach(Array(r.lines.enumerated()), id: \.offset) { _, line in
                                if line.hasPrefix("  • ") {
                                    Text(line.dropFirst(4)).font(.sCallout).foregroundStyle(.secondary)
                                        .padding(.leading, 28).fixedSize(horizontal: false, vertical: true)
                                } else {
                                    Label { Text(line).fixedSize(horizontal: false, vertical: true) } icon: {
                                        Image(systemName: "sparkle").foregroundStyle(.yellow)
                                    }
                                    .font(.sBody)
                                }
                            }
                        }
                        .padding(16).frame(maxWidth: .infinity, alignment: .leading).glassCard()
                    }
                }
                .padding(.horizontal, 24).padding(.bottom, 16)
            }
            HStack {
                Text("For all versions, open Settings › Updates › What's New.").font(.sCaption).foregroundStyle(.secondary)
                Spacer()
                Button("Got it") { dismiss() }.buttonStyle(.borderedProminent).controlSize(.large).keyboardShortcut(.defaultAction)
            }
            .padding(20)
        }
        .frame(width: 680, height: 640)
        .background { AppBackdrop() }
    }
}

struct WindowOverlays: ViewModifier {
    @Environment(AppModel.self) private var model
    func body(content: Content) -> some View {
        content
        .overlay(alignment: .bottom) { ToastView() }
        .overlay(alignment: .top) { ApplyCheckBanner() }
        .overlay(alignment: .topTrailing) { AchievementPopup() }
        .overlay(alignment: .bottomTrailing) { CompareBar() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in model.appBecameActive() }
        .background {
            // ⌘1…⌘7 jump between pages.
            // ⌘1–⌘9 for the first nine pages (there's no ⌘10: a two-digit key can't be a shortcut, and would crash).
            ForEach(Array(SidebarItem.allCases.prefix(9).enumerated()), id: \.offset) { i, item in
                Button("") { model.page = item }.keyboardShortcut(KeyEquivalent(Character(String(i + 1))), modifiers: .command).hidden()
            }
        }
    }
}

struct ResumeDropping: ViewModifier {
    @Environment(AppModel.self) private var model
    func body(content: Content) -> some View {
        content
        .fileImporter(isPresented: Binding(get: { model.pickingResume }, set: { model.pickingResume = $0 }), allowedContentTypes: AppModel.resumeTypes) { r in
            if let u = try? r.get() { model.importResume(u) }
        }
        // Drop a resume file anywhere on the window.
        .dropDestination(for: URL.self) { urls, _ in
            guard let u = urls.first(where: AppModel.isResumeFile) else { return false }
            model.importResume(u)
            return true
        } isTargeted: { model.resumeDropTarget = $0 }
        .overlay {
            if model.resumeDropTarget {
                VStack(spacing: 10) {
                    Image(systemName: "doc.badge.plus").font(.system(size: 44)).foregroundStyle(.teal)
                    Text("Drop your resume to add it").font(.sTitle2.bold())
                    Text("PDF, Word, RTF or text. It stays on your Mac.").foregroundStyle(.secondary)
                }
                .padding(36).glassCard(cornerRadius: 20)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.teal.opacity(0.12))
                .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Color.teal, style: StrokeStyle(lineWidth: 3, dash: [10, 6])).padding(8))
                .allowsHitTesting(false)
            }
        }
    }
}

struct WindowSheets: ViewModifier {
    @Environment(AppModel.self) private var model
    func body(content: Content) -> some View {
        content
        .sheet(item: Binding(get: { model.companySheet }, set: { model.companySheet = $0 })) { ref in
            CompanySheet(name: ref.name).environment(model).modifier(AppLook(s: model.settings))
        }
        .sheet(item: Binding(get: { model.celebrate }, set: { model.celebrate = $0 })) { a in CelebrateView(a: a) }
        .sheet(isPresented: Binding(get: { !model.whatsNew.isEmpty }, set: { if !$0 { model.whatsNew = []; model.markWhatsNewSeen() } })) {
            WhatsNewView().environment(model).modifier(AppLook(s: model.settings))
        }
        .sheet(isPresented: Binding(get: { model.showInsights }, set: { model.showInsights = $0 })) { InsightsView().environment(model).modifier(AppLook(s: model.settings)) }
        .sheet(isPresented: Binding(get: { model.showTypingTest }, set: { model.showTypingTest = $0 })) { TypingTestView().environment(model).modifier(AppLook(s: model.settings)) }
        .sheet(isPresented: Binding(get: { model.showCompare }, set: { model.showCompare = $0 })) { CompareView().environment(model).modifier(AppLook(s: model.settings)) }
    }
}

struct MoreWindowSheets: ViewModifier {
    @Environment(AppModel.self) private var model
    func body(content: Content) -> some View {
        content
        .sheet(isPresented: Binding(get: { model.showWeek }, set: { model.showWeek = $0 })) { WeekReportView().environment(model).modifier(AppLook(s: model.settings)) }
        .sheet(item: Binding(get: { model.offerSheet }, set: { model.offerSheet = $0 })) { r in OfferSheet(id: r.id).environment(model).modifier(AppLook(s: model.settings)) }
        .sheet(isPresented: Binding(get: { model.showOffers }, set: { model.showOffers = $0 })) { OffersView().environment(model).modifier(AppLook(s: model.settings)) }
        .sheet(item: Binding(get: { model.interviewSheet }, set: { model.interviewSheet = $0 })) { r in InterviewTimeSheet(id: r.id).environment(model).modifier(AppLook(s: model.settings)) }
        .sheet(item: Binding(get: { model.resumeFit }, set: { model.resumeFit = $0 })) { _ in ResumeFitSheet().environment(model).modifier(AppLook(s: model.settings)) }
    }
}
