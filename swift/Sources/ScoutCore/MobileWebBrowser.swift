#if os(iOS)
import SwiftUI
import WebKit
import UIKit

@MainActor
private final class WebSession: NSObject, ObservableObject, WKNavigationDelegate {
    let web: WKWebView
    let start: URL
    @Published var current: URL
    @Published var busy = true
    @Published var loadProgress = 0.0
    @Published var failure = ""
    @Published var httpStatus: Int?
    @Published var failureCode: String?
    @Published var zoom = 1.0
    @Published var canBack = false
    @Published var canForward = false
    @Published var ready = false
    @Published var completedNavigation = 0
    private var started = false
    private var observations: [NSKeyValueObservation] = []

    init(url: URL, temporary: Bool) {
        start = url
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
        if !blockTrackers { ready = true; web.load(URLRequest(url: start)); return }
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
            self.web.load(URLRequest(url: self.start))
        }
    }

    func navigate(_ url: URL) {
        guard ready, applicationBrowserURLAllowed(url) else { return }
        failure = ""
        web.load(URLRequest(url: url))
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        httpStatus = nil
        failureCode = nil
        failure = ""
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        sync()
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
            failure = "This destination is unsupported. Only public HTTPS addresses can open here."
            decisionHandler(.cancel)
            return
        }
        if action.targetFrame == nil {
            decisionHandler(.cancel)
            if action.navigationType == .linkActivated,
               browserSeparateGETAllowed(url: url, method: action.request.httpMethod,
                                         hasBody: action.request.httpBody != nil || action.request.httpBodyStream != nil) {
                webView.load(action.request)
            } else { failure = "Popup blocked. Try opening the application in Safari." }
            return
        }
        failure = ""
        decisionHandler(.allow)
    }

    func webView(_ webView: WKWebView, decidePolicyFor response: WKNavigationResponse,
                 decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
        guard response.isForMainFrame else { decisionHandler(.allow); return }
        guard let url = response.response.url, applicationBrowserURLAllowed(url), response.canShowMIMEType else {
            failure = "This page or file cannot be displayed here. Try Safari."
            decisionHandler(.cancel)
            return
        }
        if let http = response.response as? HTTPURLResponse {
            httpStatus = http.statusCode
            failure = browserHTTPProblem(http.statusCode) ?? ""
        }
        decisionHandler(.allow)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        if (error as NSError).code != NSURLErrorCancelled {
            failure = error.localizedDescription
            failureCode = String((error as NSError).code)
        }
    }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        if (error as NSError).code != NSURLErrorCancelled {
            failure = error.localizedDescription
            failureCode = String((error as NSError).code)
        }
    }
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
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
    @State private var address = ""
    @State private var addressError = ""
    @StateObject private var session: WebSession
    let temporary: Bool

    init(url: URL, temporary: Bool) {
        self.temporary = temporary
        _session = StateObject(wrappedValue: WebSession(url: url, temporary: temporary))
    }

    private var actions: some View {
        Menu {
            Button("Go to address", systemImage: "globe") {
                address = ""
                addressError = ""
                editingAddress = true
            }.disabled(!session.ready)
            Button("Find on page", systemImage: "magnifyingglass") {
                session.web.findInteraction?.presentFindNavigator(showingReplace: false)
            }
            Button("Original application", systemImage: "house") { session.web.load(URLRequest(url: session.start)) }.disabled(!session.ready)
            Button("Open externally", systemImage: "arrow.up.right.square") { openURL(session.current) }
            Button("Copy browser diagnostics", systemImage: "stethoscope") {
                UIPasteboard.general.string = browserDiagnosticSummary(host: session.current.host,
                    status: session.httpStatus, failureCode: session.failureCode,
                    privateSession: temporary, trackerProtection: blockTrackers)
            }
            if let address = browserHistoryAddress(session.current) {
                Button("Copy link without parameters", systemImage: "doc.on.doc") {
                    UIPasteboard.general.string = address
                }
            }
            if !temporary, let address = browserHistoryAddress(session.current) {
                let saved = (try? JSONDecoder().decode([BrowserBookmark].self, from: bookmarks)) ?? []
                let exists = saved.contains { $0.url == address }
                Button(exists ? "Remove bookmark" : "Bookmark without parameters", systemImage: exists ? "bookmark.slash" : "bookmark") {
                    let next = exists ? saved.filter { $0.url != address } :
                        updatedBrowserBookmarks(saved, url: session.current, name: session.current.host ?? "Application")
                    if let next, let data = try? JSONEncoder().encode(next) { bookmarks = data }
                }
            }
        } label: { Label("Browser actions", systemImage: "ellipsis.circle") }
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
                    let saved = (try? JSONDecoder().decode([BrowserBookmark].self, from: bookmarks)) ?? []
                    let visits = rememberLinks ? ((try? JSONDecoder().decode([BrowserHistoryEntry].self, from: history)) ?? []) : []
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

    var body: some View {
        let changed = applicationBrowserHostChanged(from: session.start, to: session.current)
        VStack(spacing: 0) {
            HStack {
                Button("Done") { dismiss() }
                Spacer()
                VStack(spacing: 1) {
                    if temporary { Text("Private session").font(.caption2) }
                    if changed { Text("Site changed").font(.caption2.bold()).foregroundStyle(.orange) }
                    Text(session.current.host ?? "").font(.caption.bold()).textSelection(.enabled)
                }
                Spacer()
                actions.labelStyle(.iconOnly)
            }.padding(.horizontal).frame(minHeight: 50)
            ProgressView(value: session.loadProgress)
                .opacity(session.ready && session.busy ? 1 : 0)
                .accessibilityHidden(!session.busy || !session.ready)
                .accessibilityLabel("Page loading progress")
            if !session.ready && session.failure.isEmpty { ProgressView("Preparing browser…") }
            if !session.failure.isEmpty {
                Text(session.failure).font(.caption).padding(8).frame(maxWidth: .infinity).background(.orange.opacity(0.15))
            }
            WebSurface(web: session.web)
            Divider()
            HStack {
                Button("Back", systemImage: "chevron.left") { session.web.goBack() }.disabled(!session.canBack)
                Spacer()
                Button("Forward", systemImage: "chevron.right") { session.web.goForward() }.disabled(!session.canForward)
                Spacer()
                Button(session.busy ? "Stop" : "Reload", systemImage: session.busy ? "xmark" : "arrow.clockwise") {
                    if session.busy { session.web.stopLoading() }
                    else if session.web.url != nil { session.web.reload() }
                    else { session.web.load(URLRequest(url: session.start)) }
                }.disabled(!session.ready)
                Spacer()
                Button("Zoom out", systemImage: "minus") { session.setZoom(browserNextPageZoom(session.zoom, direction: -1)) }.disabled(session.zoom <= 0.5)
                Button("\(Int((session.zoom * 100).rounded()))%") { session.setZoom(1) }.font(.callout.monospacedDigit()).accessibilityHint("Reset zoom")
                Button("Zoom in", systemImage: "plus") { session.setZoom(browserNextPageZoom(session.zoom, direction: 1)) }.disabled(session.zoom >= 2)
            }.labelStyle(.iconOnly).buttonStyle(.borderless).padding(.horizontal).frame(minHeight: 48)
        }
        .onAppear { session.open(blockTrackers: blockTrackers) }
        .onChange(of: session.completedNavigation) { _, _ in
            guard let finished = session.web.url,
                  let address = browserVisitedPageAddress(finished, rememberLinks: rememberLinks,
                                                           rememberPages: rememberPages, privateSession: temporary),
                  let url = URL(string: address) else { return }
            let visits = (try? JSONDecoder().decode([BrowserHistoryEntry].self, from: history)) ?? []
            let updated = updatedBrowserHistory(visits, visit: url, limit: 75)
            if let encoded = try? JSONEncoder().encode(updated) { history = encoded }
        }
        .sheet(isPresented: $editingAddress) { addressSheet }
        .interactiveDismissDisabled()
    }
}
#endif
