#if os(iOS)
import SwiftUI
import WebKit
import UIKit

@MainActor
private final class WebSession: NSObject, ObservableObject, WKNavigationDelegate {
    let web: WKWebView
    let start: URL
    private let privateSession: Bool
    @Published var current: URL
    @Published var busy = true
    @Published var loadProgress = 0.0
    @Published var failure = ""
    @Published private(set) var failureHandoff: BrowserFailureHandoff?
    @Published var httpStatus: Int?
    @Published var failureCode: String?
    @Published var zoom = 1.0
    @Published var canBack = false
    @Published var canForward = false
    @Published var ready = false
    @Published var completedNavigation = 0
    @Published private(set) var recentSiteHosts: [String] = []
    private var requestedAddress: URL?
    private var failedAddress: URL?
    private var started = false
    private var observations: [NSKeyValueObservation] = []

    init(url: URL, temporary: Bool) {
        start = url
        privateSession = temporary
        current = url
        let config = WKWebViewConfiguration()
        if temporary { config.websiteDataStore = .nonPersistent() }
        web = WKWebView(frame: .zero, configuration: config)
        super.init()
        web.navigationDelegate = self
        web.allowsBackForwardNavigationGestures = true
        web.isFindInteractionEnabled = true
        observations = [
            web.observe(\.url, options: [.new]) { [weak self] _, _ in Task { @MainActor in self?.sync() } },
            web.observe(\.canGoBack, options: [.new]) { [weak self] _, _ in Task { @MainActor in self?.sync() } },
            web.observe(\.canGoForward, options: [.new]) { [weak self] _, _ in Task { @MainActor in self?.sync() } },
            web.observe(\.isLoading, options: [.new]) { [weak self] _, _ in Task { @MainActor in self?.sync() } },
            web.observe(\.estimatedProgress, options: [.new]) { [weak self] _, _ in Task { @MainActor in self?.sync() } }
        ]
    }

    private func sync() {
        if let url = web.url, applicationBrowserURLAllowed(url), current.absoluteString != url.absoluteString { current = url }
        if canBack != web.canGoBack { canBack = web.canGoBack }
        if canForward != web.canGoForward { canForward = web.canGoForward }
        if busy != web.isLoading { busy = web.isLoading }
        let estimate = web.estimatedProgress
        if loadProgress != estimate { loadProgress = estimate }
    }

    func open(blockTrackers: Bool) {
        guard !started, applicationBrowserURLAllowed(start) else { return }
        started = true
        if !blockTrackers { ready = true; navigate(start); return }
        WKContentRuleListStore.default().compileContentRuleList(forIdentifier: "JobPerch.trackers.v1",
            encodedContentRuleList: applicationBrowserTrackerRulesJSON()) { [weak self] rules, _ in
            guard let self else { return }
            guard let rules else {
                self.busy = false
                self.failure = "Tracker rules could not load. Close and retry or change Browser settings."
                return
            }
            self.web.configuration.userContentController.add(rules)
            self.ready = true
            self.navigate(self.start)
        }
    }

    func navigate(_ url: URL, ignoringCache: Bool = false) {
        guard ready, applicationBrowserURLAllowed(url) else { return }
        failure = ""
        failureCode = nil
        httpStatus = nil
        failedAddress = nil
        failureHandoff = nil
        requestedAddress = url
        // A deliberate reload or retry starts a clean GET, not a form resubmission.
        let cachePolicy: URLRequest.CachePolicy = ignoringCache ? .reloadIgnoringLocalCacheData : .useProtocolCachePolicy
        web.load(URLRequest(url: url, cachePolicy: cachePolicy))
    }

    var recoveryAddress: URL {
        browserRecoveryAddress(reported: failedAddress, requested: requestedAddress, current: current) ?? start
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        httpStatus = nil
        failureCode = nil
        failure = ""
    }

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        guard let address = webView.url else { return }
        let next = updatedBrowserSiteTrail(recentSiteHosts, committedAddress: address)
        if next != recentSiteHosts { recentSiteHosts = next }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        sync()
        requestedAddress = nil
        completedNavigation &+= 1
    }

    func setZoom(_ value: Double) {
        zoom = browserPageZoom(value)
        web.pageZoom = CGFloat(zoom)
    }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard action.targetFrame?.isMainFrame != false else { decisionHandler(.allow); return }
        guard let url = action.request.url, applicationBrowserURLAllowed(url) else {
            failureHandoff = nil
            failure = "This destination is unsupported. Only public HTTPS addresses can open here."
            decisionHandler(.cancel)
            return
        }
        if action.targetFrame == nil {
            decisionHandler(.cancel)
            if action.navigationType == .linkActivated,
               browserSeparateGETAllowed(url: url, method: action.request.httpMethod,
                                         hasBody: action.request.httpBody != nil || action.request.httpBodyStream != nil) {
                requestedAddress = url
                failedAddress = nil
                webView.load(action.request)
            } else {
                failureHandoff = nil
                failure = "Popup blocked. Try opening the application in Safari."
            }
            return
        }
        requestedAddress = url
        failedAddress = nil
        failureHandoff = nil
        failure = ""
        decisionHandler(.allow)
    }

    func webView(_ webView: WKWebView, decidePolicyFor response: WKNavigationResponse,
                 decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
        guard response.isForMainFrame else { decisionHandler(.allow); return }
        guard let url = response.response.url, applicationBrowserURLAllowed(url) else {
            failureHandoff = nil
            failure = "This destination is unsupported. Only public HTTPS addresses can open here."
            decisionHandler(.cancel)
            return
        }
        guard response.canShowMIMEType else {
            failedAddress = url
            failureHandoff = browserFailureHandoff(knownAddress: url, privateSession: privateSession)
            failure = "This page or file cannot be displayed here."
            decisionHandler(.cancel)
            return
        }
        if let http = response.response as? HTTPURLResponse {
            httpStatus = http.statusCode
            failure = browserHTTPProblem(http.statusCode) ?? ""
            failedAddress = failure.isEmpty ? nil : url
            failureHandoff = browserFailureHandoff(knownAddress: failedAddress, privateSession: privateSession)
        }
        decisionHandler(.allow)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        reportFailure(error)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        reportFailure(error)
    }

    private func reportFailure(_ error: Error) {
        let underlying = error as NSError
        guard underlying.code != NSURLErrorCancelled else { return }
        failedAddress = underlying.userInfo[NSURLErrorFailingURLErrorKey] as? URL ?? requestedAddress
        failureHandoff = browserFailureHandoff(knownAddress: failedAddress, privateSession: privateSession)
        switch underlying.code {
        case NSURLErrorNotConnectedToInternet, NSURLErrorNetworkConnectionLost:
            failure = "The connection was interrupted. Retry when connected."
        case NSURLErrorTimedOut:
            failure = "This page took too long to respond."
        default:
            failure = "This page couldn’t load."
        }
        failureCode = String(underlying.code)
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        failureHandoff = browserFailureHandoff(knownAddress: requestedAddress ?? webView.url, privateSession: privateSession)
        failure = "The page stopped responding. Reload to try again."
        failureCode = "Web content process terminated"
    }
}

private struct WebSurface: UIViewRepresentable {
    let web: WKWebView
    func makeUIView(context: Context) -> WKWebView { web }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
    static func dismantleUIView(_ uiView: WKWebView, coordinator: ()) { uiView.stopLoading() }
}

@MainActor
struct MobileWebBrowser: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @AppStorage("jobperch.browserBookmarks") private var bookmarks = Data()
    @AppStorage("jobperch.blockWebTrackers") private var blockTrackers = true
    @AppStorage("jobperch.keepLaunchHistory") private var rememberLinks = false
    @AppStorage("jobperch.keepPageHistory") private var rememberPages = false
    @AppStorage("jobperch.launchHistory") private var history = Data()
    @State private var editingAddress = false
    @State private var showNavigationHistory = false
    @State private var navigationQuery = ""
    @State private var showBookmarks = false
    @State private var showSavedHistory = false
    @State private var showSiteInformation = false
    @State private var focusMode = false
    @State private var showPrivateCompanion = false
    @State private var savedHistoryQuery = ""
    @State private var savedHistoryPeriod = BrowserHistoryPeriod.all
    @State private var confirmClearHistory = false
    @State private var bookmarkQuery = ""
    @State private var editingBookmark: BrowserBookmark?
    @State private var bookmarkName = ""
    @State private var showBookmarkEditor = false
    @State private var address = ""
    @State private var addressError = ""
    @State private var pendingPageReset: PageReset?
    @State private var confirmPageReset = false
    @State private var pendingFailureHandoff: BrowserFailureHandoff?
    @State private var confirmFailureHandoff = false
    @State private var pendingAddressCopy: String?
    @State private var confirmAddressCopy = false

    private enum PageReset: Equatable {
        case reload, withoutCache, original

        var title: String {
            switch self {
            case .reload: return "Reload the application page?"
            case .withoutCache: return "Reload the application page without cache?"
            case .original: return "Return to the original application?"
            }
        }

        var button: String {
            switch self {
            case .reload: return "Reload page"
            case .withoutCache: return "Reload without cache"
            case .original: return "Return to original page"
            }
        }
    }

    @StateObject private var session: WebSession
    let temporary: Bool

    init(url: URL, temporary: Bool) {
        self.temporary = temporary
        _session = StateObject(wrappedValue: WebSession(url: url, temporary: temporary))
    }

    private var storedHistory: [BrowserHistoryEntry] {
        (try? JSONDecoder().decode([BrowserHistoryEntry].self, from: history)) ?? []
    }

    private func writeHistory(_ entries: [BrowserHistoryEntry]) {
        guard !temporary, let data = try? JSONEncoder().encode(entries) else { return }
        history = data
    }

    private var storedBookmarks: [BrowserBookmark] {
        (try? JSONDecoder().decode([BrowserBookmark].self, from: bookmarks)) ?? []
    }

    private func writeBookmarks(_ entries: [BrowserBookmark]?) {
        guard !temporary, let entries, let data = try? JSONEncoder().encode(entries) else { return }
        bookmarks = data
    }

    private var privateCompanionAddress: URL? {
        privateApplicationCompanionAddress(original: session.start, alreadyPrivate: temporary)
    }

    private var actions: some View {
        Menu {
            Button("Go to address", systemImage: "globe") {
                address = ""
                addressError = ""
                editingAddress = true
            }.disabled(!session.ready)
            Button("Enter focus mode", systemImage: "arrow.up.left.and.arrow.down.right") {
                focusMode = true
            }
            Button("Website and privacy", systemImage: "info.circle") {
                showSiteInformation = true
            }
            Button("Pages in this tab", systemImage: "list.bullet") {
                showNavigationHistory = true
            }.disabled(!session.canBack && !session.canForward)
            Button("Find on page", systemImage: "magnifyingglass") {
                session.web.findInteraction?.presentFindNavigator(showingReplace: false)
            }
            Menu("Page zoom", systemImage: "textformat.size") {
                ForEach(browserPageZoomPresets, id: \.self) { preset in
                    Button { session.setZoom(preset) } label: {
                        Label(browserPageZoomLabel(preset),
                              systemImage: abs(session.zoom - preset) < 0.001 ? "checkmark" : "magnifyingglass")
                    }
                }
            }.disabled(!session.ready)
            Button("Reload without cache", systemImage: "arrow.clockwise") {
                requestReset(.withoutCache)
            }.disabled(!session.ready || session.busy)
            Button("Original application", systemImage: "house") {
                requestReset(.original)
            }.disabled(!session.ready)
            if privateCompanionAddress != nil {
                Button("Open original job privately", systemImage: "eye.slash") {
                    showPrivateCompanion = true
                }
                .accessibilityHint("Opens a separate browser without moving this page")
            }
            if session.failure.isEmpty {
                Button("Open externally", systemImage: "arrow.up.right.square") {
                    openURL(session.current)
                }
            } else if let handoff = session.failureHandoff {
                Button("Open failed page externally", systemImage: "arrow.up.right.square") {
                    requestFailureHandoff(handoff)
                }
            }
            Button("Copy browser diagnostics", systemImage: "stethoscope") {
                UIPasteboard.general.string = browserDiagnosticSummary(host: session.current.host,
                    status: session.httpStatus, failureCode: session.failureCode,
                    privateSession: temporary, trackerProtection: blockTrackers)
            }
            if let plan = browserExactAddressCopyPlan(session.current) {
                Button("Copy full page address", systemImage: "link") {
                    if plan.requiresConfirmation {
                        pendingAddressCopy = plan.address
                        confirmAddressCopy = true
                    } else { copyLocalAddress(plan.address) }
                }
            }
            if let address = browserHistoryAddress(session.current) {
                Button("Copy link without parameters", systemImage: "doc.on.doc") {
                    if temporary { copyLocalAddress(address) }
                    else { UIPasteboard.general.string = address }
                }
            }
            if !temporary {
                Button("Saved browsing history", systemImage: "clock.arrow.circlepath") {
                    showSavedHistory = true
                }
                Button("Manage bookmarks", systemImage: "book.closed") {
                    showBookmarks = true
                }.disabled(!session.ready)
                if let address = browserHistoryAddress(session.current) {
                    let exists = storedBookmarks.contains { $0.url == address }
                    Button(exists ? "Remove bookmark" : "Bookmark without parameters",
                           systemImage: exists ? "bookmark.slash" : "bookmark") {
                        let saved = storedBookmarks
                        writeBookmarks(exists ? saved.filter { $0.url != address } :
                            updatedBrowserBookmarks(saved, url: session.current,
                                                    name: session.current.host ?? "Application"))
                    }
                }
            }
        } label: { Label("Browser actions", systemImage: "ellipsis.circle") }
    }

    private func requestFailureHandoff(_ handoff: BrowserFailureHandoff) {
        pendingFailureHandoff = handoff
        confirmFailureHandoff = true
    }

    private func copyLocalAddress(_ address: String) {
        UIPasteboard.general.setItems([["public.utf8-plain-text": address]],
                                      options: [.localOnly: true, .expirationDate: Date().addingTimeInterval(120)])
    }

    private func performReset(_ reset: PageReset) {
        session.navigate(reset == .original ? session.start : session.recoveryAddress,
                         ignoringCache: reset == .withoutCache)
    }

    private func requestReset(_ reset: PageReset) {
        guard session.ready else { return }
        if session.web.url != nil {
            pendingPageReset = reset
            confirmPageReset = true
        } else {
            performReset(reset)
        }
    }

    private func go(_ value: String) {
        guard let url = parsedApplicationBrowserAddress(value) else {
            addressError = "Enter a public HTTPS address."
            return
        }
        editingAddress = false
        session.navigate(url)
    }

    private var addressSheet: some View {
        NavigationStack {
            List {
                TextField("Website address", text: $address)
                    .textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL)
                    .submitLabel(.go).onSubmit { go(address) }
                if !addressError.isEmpty { Text(addressError).foregroundStyle(.red).font(.caption) }
                if !temporary {
                    let saved = openableBrowserBookmarks(storedBookmarks)
                    let visits = rememberLinks ? storedHistory : []
                    let options = browserAddressSuggestions(query: address, bookmarks: saved, history: visits)
                    if !options.isEmpty {
                        Section("Suggestions") {
                            ForEach(options) { option in
                                Button { go(option.url) } label: {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Label(option.title, systemImage: option.isBookmark ? "bookmark" : "clock")
                                        Text(option.url).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Go to address")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { editingAddress = false } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Go") { go(address) }.disabled(address.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }

    private var siteIdentity: BrowserSiteIdentity {
        browserSiteIdentity(original: session.start, current: session.current)
    }

    private var trackerStatus: String {
        if !blockTrackers { return "Off" }
        if session.ready { return "On" }
        return session.failure.isEmpty ? "Preparing" : "Not active"
    }

    private var siteInformationSheet: some View {
        let identity = siteIdentity
        return NavigationStack {
            List {
                Section("Website") {
                    LabeledContent("Current site") {
                        Text(identity.currentHost ?? "Unknown").textSelection(.enabled)
                    }
                    LabeledContent("Original application") {
                        Text(identity.originalHost ?? "Unknown").textSelection(.enabled)
                    }
                    if let host = identity.currentHost {
                        Button("Copy current domain", systemImage: "doc.on.doc") { copyLocalAddress(host) }
                    }
                    if identity.hostChanged {
                        Text("Hiring sites sometimes redirect to another domain. Check the current address before entering passwords or personal details.")
                    }
                    if identity.usesInternationalDomain {
                        Text("The address uses an international domain name. This can be legitimate, but look carefully for a domain that imitates another site.")
                    }
                }
                if !session.recentSiteHosts.isEmpty {
                    Section("Recent sites in this session") {
                        ForEach(Array(session.recentSiteHosts.reversed().enumerated()), id: \.offset) { item in
                            Text(item.element).textSelection(.enabled)
                        }
                        Text("Only domain names are shown. This list disappears when this browser closes.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                Section("Session privacy") {
                    LabeledContent("Website storage", value: temporary ? "Private session" : "Remembered session")
                    LabeledContent("Tracker protection", value: trackerStatus)
                    Text(temporary
                         ? "Website cookies do not persist after this session. JobPerch does not add browsing history or bookmarks from this session."
                         : "Website cookies can persist between JobPerch windows. Safari and other external browsers use separate website storage.")
                        .foregroundStyle(.secondary)
                    if privateCompanionAddress != nil {
                        Text("Use Open original job privately in Browser Actions to check the original link without navigating away from this page.")
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("Website and privacy")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { showSiteInformation = false }
                }
            }
        }
    }

    private var savedHistorySheet: some View {
        let saved = storedHistory
        let days = groupedBrowserHistory(saved, query: savedHistoryQuery, period: savedHistoryPeriod)
        return NavigationStack {
            List {
                Picker("Time range", selection: $savedHistoryPeriod) {
                    ForEach(BrowserHistoryPeriod.allCases) { period in
                        Text(period.title).tag(period)
                    }
                }
                if days.isEmpty {
                    Text(saved.isEmpty ? "No saved browsing history" : "No matching pages")
                        .foregroundStyle(.secondary)
                }
                ForEach(days) { group in
                    Section {
                        ForEach(group.entries) { entry in
                            savedHistoryRow(entry)
                        }
                    } header: {
                        Text(group.day, format: .dateTime.weekday().month().day())
                    }
                }
                if !rememberLinks {
                    Text("History recording is off. This list shows only previously saved entries.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } else if !rememberPages {
                    Text("JobPerch remembers opened application links, not later pages in the browser.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .searchable(text: $savedHistoryQuery, prompt: "Find saved pages")
            .navigationTitle("Saved browsing history")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Clear all", role: .destructive) { confirmClearHistory = true }
                        .disabled(history.isEmpty || saved.isEmpty)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { showSavedHistory = false }
                }
            }
            .confirmationDialog("Clear saved browsing history?", isPresented: $confirmClearHistory) {
                Button("Clear all history", role: .destructive) { writeHistory([]) }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This removes saved links from JobPerch on this device. It does not clear site cookies or change your history settings.")
            }
        }
    }

    private func savedHistoryRow(_ entry: BrowserHistoryEntry) -> some View {
        Button {
            guard !temporary, session.ready, let url = URL(string: entry.url),
                  browserHistoryAddress(url) == entry.url else { return }
            showSavedHistory = false
            session.navigate(url)
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text(URL(string: entry.url)?.host ?? "").lineLimit(1)
                Text(entry.url).font(.caption).foregroundStyle(.secondary).lineLimit(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .disabled(!session.ready)
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button(role: .destructive) {
                writeHistory(storedHistory.filter { $0.id != entry.id })
            } label: {
                Label("Remove", systemImage: "trash")
            }
        }
    }

    private var bookmarksSheet: some View {
        let saved = openableBrowserBookmarks(storedBookmarks)
        let matches = matchingBrowserBookmarks(saved, query: bookmarkQuery)
        return NavigationStack {
            List {
                if matches.isEmpty {
                    Text(saved.isEmpty ? "No browser bookmarks yet" : "No matching bookmarks")
                        .foregroundStyle(.secondary)
                }
                ForEach(matches) { item in
                    Button {
                        guard !temporary, let url = URL(string: item.url),
                              browserHistoryAddress(url) == item.url else { return }
                        showBookmarks = false
                        session.navigate(url)
                    } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            Label(item.name, systemImage: item.isPinned ? "pin.fill" : "bookmark")
                                .lineLimit(2)
                            Text(URL(string: item.url)?.host ?? "").font(.caption)
                                .foregroundStyle(.secondary).lineLimit(1)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .contextMenu {
                        Button("Rename", systemImage: "pencil") {
                            editingBookmark = item
                            bookmarkName = item.name
                            showBookmarkEditor = true
                        }
                        Button(item.isPinned ? "Unpin" : "Pin", systemImage: item.isPinned ? "pin.slash" : "pin") {
                            writeBookmarks(editedBrowserBookmark(storedBookmarks, id: item.id, pinned: !item.isPinned))
                        }
                        Button(role: .destructive) {
                            writeBookmarks(storedBookmarks.filter { $0.id != item.id })
                        } label: {
                            Label("Remove", systemImage: "trash")
                        }
                    }
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        Button(role: .destructive) {
                            writeBookmarks(storedBookmarks.filter { $0.id != item.id })
                        } label: {
                            Label("Remove", systemImage: "trash")
                        }
                    }
                }
            }
            .searchable(text: $bookmarkQuery, prompt: "Find bookmarks")
            .navigationTitle("Browser bookmarks")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { showBookmarks = false }
                }
            }
            .alert("Rename bookmark", isPresented: $showBookmarkEditor) {
                TextField("Bookmark name", text: $bookmarkName)
                Button("Save") {
                    if let editingBookmark {
                        writeBookmarks(editedBrowserBookmark(storedBookmarks, id: editingBookmark.id,
                                                            name: bookmarkName))
                    }
                    editingBookmark = nil
                    bookmarkName = ""
                }
                Button("Cancel", role: .cancel) {
                    editingBookmark = nil
                    bookmarkName = ""
                }
            }
        }
    }

    private func historyRow(_ item: WKBackForwardListItem, fallback: String) -> some View {
        Button {
            guard applicationBrowserURLAllowed(item.url) else { return }
            showNavigationHistory = false
            // Use WebKit's existing item instead of opening a new page or reissuing its URL.
            session.web.go(to: item)
        } label: {
            VStack(alignment: .leading, spacing: 3) {
                Text(browserSessionPageTitle(item.title, address: item.url, fallback: fallback))
                    .lineLimit(2)
                if let host = item.url.host {
                    Text(host).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var navigationHistorySheet: some View {
        let navigation = session.web.backForwardList
        let previous = Array(navigation.backList.reversed().lazy.filter {
            browserSessionPageMatches(navigationQuery, title: $0.title, address: $0.url)
        }.prefix(20))
        let next = Array(navigation.forwardList.lazy.filter {
            browserSessionPageMatches(navigationQuery, title: $0.title, address: $0.url)
        }.prefix(20))
        let showsCurrent = browserSessionPageMatches(navigationQuery, title: navigation.currentItem?.title,
                                                     address: session.current)
        return NavigationStack {
            List {
                if previous.isEmpty && next.isEmpty && !showsCurrent {
                    Text("No matching pages").foregroundStyle(.secondary)
                }
                if !previous.isEmpty {
                    Section("Back") {
                        ForEach(previous.indices, id: \.self) { index in
                            historyRow(previous[index], fallback: "Previous page")
                        }
                    }
                }
                if showsCurrent {
                    Section("Current") {
                        Label(browserSessionPageTitle(navigation.currentItem?.title, address: session.current,
                                                      fallback: "Current page"), systemImage: "location.fill")
                            .foregroundStyle(Color.accentColor)
                    }
                }
                if !next.isEmpty {
                    Section("Forward") {
                        ForEach(next.indices, id: \.self) { index in
                            historyRow(next[index], fallback: "Next page")
                        }
                    }
                }
            }
            .searchable(text: $navigationQuery, prompt: "Find by title or domain")
            .navigationTitle("Pages in this tab")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { showNavigationHistory = false }
                }
            }
        }
    }

    private var navigationToolbar: some View {
        HStack {
            Button("Back", systemImage: "chevron.left") { session.web.goBack() }.disabled(!session.canBack)
            Spacer()
            Button("Forward", systemImage: "chevron.right") { session.web.goForward() }.disabled(!session.canForward)
            Spacer()
            Button(session.busy ? "Stop" : "Reload", systemImage: session.busy ? "xmark" : "arrow.clockwise") {
                if session.busy { session.web.stopLoading() }
                else { requestReset(.reload) }
            }.disabled(!session.ready)
            Spacer()
            Button("Zoom out", systemImage: "minus") { session.setZoom(browserNextPageZoom(session.zoom, direction: -1)) }.disabled(session.zoom <= 0.5)
            Button(browserPageZoomLabel(session.zoom)) { session.setZoom(1) }.font(.callout.monospacedDigit()).accessibilityHint("Reset zoom")
            Button("Zoom in", systemImage: "plus") { session.setZoom(browserNextPageZoom(session.zoom, direction: 1)) }.disabled(session.zoom >= 2)
        }.labelStyle(.iconOnly).buttonStyle(.borderless).padding(.horizontal).frame(minHeight: 48)
    }

    var body: some View {
        let identity = siteIdentity
        VStack(spacing: 0) {
            HStack {
                Button("Done") { dismiss() }
                Spacer()
                Button {
                    showSiteInformation = true
                } label: {
                    VStack(spacing: 1) {
                        if temporary { Text("Private session").font(.caption2) }
                        if identity.hostChanged {
                            Text("Site changed").font(.caption2.bold()).foregroundStyle(.orange)
                        } else if identity.usesInternationalDomain {
                            Text("Check the domain").font(.caption2.bold()).foregroundStyle(.orange)
                        }
                        Text(identity.currentHost ?? "Website").font(.caption.bold()).lineLimit(1)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityHint("Shows the original site and session privacy")
                Spacer()
                if focusMode {
                    Button {
                        focusMode = false
                    } label: {
                        Label("Show browser controls", systemImage: "arrow.down.right.and.arrow.up.left")
                            .labelStyle(.iconOnly)
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Exits focus mode without leaving this page")
                } else {
                    actions.labelStyle(.iconOnly)
                }
            }.padding(.horizontal).frame(minHeight: focusMode ? 44 : 50)
            ProgressView(value: session.loadProgress)
                .opacity(session.ready && session.busy ? 1 : 0)
                .accessibilityHidden(!session.busy || !session.ready)
                .accessibilityLabel("Page loading progress")
            if !session.ready && session.failure.isEmpty { ProgressView("Preparing browser…") }
            if !session.failure.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text(session.failure).font(.caption)
                    if session.ready {
                        Button("Retry page", systemImage: "arrow.clockwise") {
                            requestReset(.reload)
                        }
                        .font(.caption.bold())
                    }
                    if let handoff = session.failureHandoff {
                        Button("Open failed page externally", systemImage: "arrow.up.right.square") {
                            requestFailureHandoff(handoff)
                        }
                        .font(.caption.bold())
                    }
                }
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.orange.opacity(0.15))
            }
            // Keep the same live WKWebView while the surrounding controls change.
            WebSurface(web: session.web)
            if !focusMode {
                Divider()
                navigationToolbar
            }
        }
        .onAppear { session.open(blockTrackers: blockTrackers) }
        .onChange(of: session.completedNavigation) { _, _ in
            guard let finished = session.web.url,
                  let address = browserVisitedPageAddress(finished, rememberLinks: rememberLinks,
                                                           rememberPages: rememberPages, privateSession: temporary),
                  let url = URL(string: address) else { return }
            writeHistory(updatedBrowserHistory(storedHistory, visit: url, limit: 75))
        }
        .sheet(isPresented: $editingAddress) { addressSheet }
        .sheet(isPresented: $showSiteInformation) { siteInformationSheet }
        .sheet(isPresented: $showPrivateCompanion) {
            if let address = privateCompanionAddress {
                MobileWebBrowser(url: address, temporary: true)
            }
        }
        .sheet(isPresented: $showSavedHistory, onDismiss: {
            savedHistoryQuery = ""
            savedHistoryPeriod = .all
        }) { savedHistorySheet }
        .sheet(isPresented: $showBookmarks, onDismiss: { bookmarkQuery = "" }) {
            bookmarksSheet
        }
        .sheet(isPresented: $showNavigationHistory, onDismiss: { navigationQuery = "" }) {
            navigationHistorySheet
        }
        .confirmationDialog(pendingPageReset?.title ?? "Reload the application page?",
                            isPresented: $confirmPageReset, titleVisibility: .visible) {
            if let pendingPageReset {
                Button(pendingPageReset.button) { performReset(pendingPageReset) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Unsaved information on the current webpage may be lost.")
        }
        .confirmationDialog("Copy the full page address?", isPresented: $confirmAddressCopy) {
            Button("Copy full address") {
                if let pendingAddressCopy { copyLocalAddress(pendingAddressCopy) }
                pendingAddressCopy = nil
            }
            Button("Cancel", role: .cancel) { pendingAddressCopy = nil }
        } message: {
            Text("The address may contain private information. It stays on this device’s clipboard for up to two minutes.")
        }
        .confirmationDialog("Open in external browser?", isPresented: $confirmFailureHandoff, presenting: pendingFailureHandoff) { handoff in
            Button("Open external browser") { openURL(handoff.address); pendingFailureHandoff = nil }
            Button("Cancel", role: .cancel) { pendingFailureHandoff = nil }
        } message: { handoff in
            Text(handoff.explanation)
        }
        .interactiveDismissDisabled()
    }
}
#endif
