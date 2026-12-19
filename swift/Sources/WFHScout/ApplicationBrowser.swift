import SwiftUI
import AppKit
import WebKit
import ScoutCore

/// Window resizing is owned by the plain AppKit content view, not the SwiftUI
/// host. In particular, do not install an NSHostingController as the window's
/// contentViewController: its window layout notifications can trigger recursive
/// constraint updates even when its sizingOptions are empty.
@MainActor
func installBrowserContent<Content: View>(_ content: Content, in window: NSWindow) {
    let bounds = window.contentView?.bounds ?? CGRect(origin: .zero, size: window.contentLayoutRect.size)
    let container = NSView(frame: bounds)
    let host = NSHostingView(rootView: content.frame(maxWidth: .infinity, maxHeight: .infinity))
    host.sizingOptions = []
    host.frame = container.bounds
    host.autoresizingMask = [.width, .height]
    container.addSubview(host)
    window.contentView = container
}

/// Each application gets its own native window, sharing website sessions only when enabled.
/// No page scripting bridge, credential injection, or automatic form submission.
@MainActor
final class ApplicationBrowserWindow: NSWindowController, NSWindowDelegate {
    private let onClose: () -> Void
    private let session: ApplicationWebSession
    private weak var model: AppModel?
    private let job: Job
    private var closeConfirmationOpen = false
    let token: UUID
    private(set) var isClosed = false
    init(job: Job, url: URL, model: AppModel, token: UUID, persistent: Bool,
         onClose: @escaping () -> Void) {
        self.onClose = onClose
        self.token = token
        self.model = model
        self.job = job
        let history = model.browserHistory
        let bookmarks = model.browserBookmarks
        // Private windows get a fresh memory-only checklist, never the saved one.
        let applicationProgress = persistent ? model.browserApplicationProgress : BrowserApplicationProgressStore(directory: nil)
        let session = ApplicationWebSession(url: url, persistent: persistent,
                                            blockTrackers: model.settings.browserBlockTrackers,
                                            onExternal: { [weak model] address in
            model?.openApplicationInExternalBrowser(address, job: job)
        }) { [weak model] address in
            guard persistent, model?.clearingBrowserData == false, model?.settings.rememberBrowserHistory == true,
                  model?.settings.rememberBrowserSessions == true else { return }
            history.record(address)
        }
        self.session = session
        let content = ApplicationBrowserView(job: job, session: session, history: history, bookmarks: bookmarks,
                                             applicationProgress: applicationProgress,
                                             initialShowDetails: model.settings.browserShowJobDetails)
            .environment(model).modifier(AppLook(s: model.settings))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1050, height: 780),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable],
                              backing: .buffered, defer: false)
        window.title = (persistent ? "Apply · " : "Private application · ") + job.company
        window.minSize = NSSize(width: 760, height: 520)
        window.isReleasedWhenClosed = false
        installBrowserContent(content, in: window)
        if UITest.on {
            window.center()
        } else {
            if !window.setFrameUsingName("WFHbook.ApplicationBrowser") { window.center() }
            window.setFrameAutosaveName("WFHbook.ApplicationBrowser")
        }
        super.init(window: window)
        window.delegate = self
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func bringForward() {
        guard !isClosed else { return }
        if window?.isMiniaturized == true { window?.deminiaturize(nil) }
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
        session.showPopup()
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        guard !isClosed else { return true }
        let unfinished = model?.settings.browserConfirmClose == true && model?.isApplied(job) == false
        guard session.downloading || session.hasPopup || unfinished else { return true }
        guard !closeConfirmationOpen, sender.attachedSheet == nil else { return false }
        closeConfirmationOpen = true
        let alert = NSAlert()
        alert.messageText = "Close this application?"
        var details = "Unsaved information on the website may be lost."
        if session.downloading { details += " The active download will be canceled." }
        if session.hasPopup { details += " The sign-in window will also close." }
        alert.informativeText = details
        alert.addButton(withTitle: "Keep open")
        alert.addButton(withTitle: "Close application")
        alert.beginSheetModal(for: sender) { [weak self, weak sender] result in
            guard let self else { return }
            self.closeConfirmationOpen = false
            if result == .alertSecondButtonReturn && !self.isClosed {
                sender?.close()
            }
        }
        return false
    }

    func windowWillClose(_ notification: Notification) {
        isClosed = true
        session.shutdown()
        // Keep the controller alive until this delegate callback returns.
        let close = onClose
        DispatchQueue.main.async { close() }
    }
}

@MainActor
final class ApplicationWebSession: NSObject, ObservableObject, WKNavigationDelegate, WKUIDelegate, WKDownloadDelegate {
    let webView: WKWebView
    let originalURL: URL
    let persistent: Bool
    private let onVisit: (URL) -> Void
    private let onExternal: (URL) -> Void

    var canOpenExternally: Bool { applicationBrowserURLAllowed(externalAddress) }

    func openExternally() {
        guard !closed, canOpenExternally else { return }
        onExternal(externalAddress)
    }
    @Published private(set) var address: URL
    @Published private(set) var canGoBack = false
    @Published private(set) var canGoForward = false
    @Published private(set) var loading = false
    @Published private(set) var loadProgress = 0.0
    @Published private(set) var zoom = 1.0
    @Published private(set) var pageTitle = ""
    @Published private(set) var recentSiteHosts: [String] = []
    @Published var message: String?
    @Published private(set) var downloadStatus: String?
    @Published private(set) var completedDownload: URL?
    @Published private(set) var recentDownloads: [BrowserCompletedDownload] = []
    @Published private(set) var downloadExpectedBytes: Int64?
    @Published private(set) var downloadSourceHost: String?
    @Published private(set) var canRetryDownload = false
    private var retryDownloadURL: URL?
    private var retryDownloadToken: UUID?

    func retryDownload() {
        guard !closed, !downloading, canRetryDownload, let url = retryDownloadURL,
              applicationBrowserURLAllowed(url) else { return }
        let token = UUID()
        retryDownloadToken = token
        canRetryDownload = false
        downloading = true
        downloadStatus = "Requesting download again…"
        webView.startDownload(using: URLRequest(url: url)) { [weak self] download in
            guard let self, !self.closed, self.retryDownloadToken == token else {
                download.cancel { _ in }
                return
            }
            self.retryDownloadToken = nil
            self.beginDownload(download, retryURL: url)
        }
    }

    func dismissDownloadStatus() {
        guard !downloading else { return }
        downloadStatus = nil
        retryDownloadURL = nil
        canRetryDownload = false
        downloadExpectedBytes = nil
        downloadSourceHost = nil
    }

    func clearRecentDownloads() {
        recentDownloads.removeAll()
    }
    @Published private(set) var downloading = false
    private var activeDownload: WKDownload?
    private var downloadDestination: URL?
    private var failedAddress: URL?
    private var requestedAddress: URL?
    private var currentNavigation: WKNavigation?
    @Published private(set) var pageFailure = false
    @Published private(set) var httpStatus: Int?
    @Published private(set) var failureCode: String?

    var diagnostics: String {
        browserDiagnosticSummary(host: externalAddress.host, status: httpStatus,
                                 failureCode: failureCode, privateSession: !persistent,
                                 trackerProtection: trackerProtectionEnabled)
    }
    var externalAddress: URL { failedAddress ?? requestedAddress ?? address }
    private var observations: [NSKeyValueObservation] = []
    private var closed = false
    private let isPopup: Bool
    private var popup: ApplicationPopupWindow?
    private var popupToken: UUID?
    private var popupHasCommittedHTTPS = false
    @Published private(set) var hasPopup = false
    @Published private(set) var scriptPopupHost: String?
    var allowsScriptPopupsHere: Bool {
        guard let host = scriptPopupHost else { return false }
        return applicationBrowserPopupPermissionHost(address) == host
    }

    func setScriptPopupPermission(_ enabled: Bool) {
        guard !closed, !isPopup else { return }
        scriptPopupHost = enabled ? applicationBrowserPopupPermissionHost(address) : nil
    }

    private func permitsScriptPopup(from frame: WKFrameInfo) -> Bool {
        let origin = frame.securityOrigin
        return frame.isMainFrame && browserScriptPopupPermissionAllowed(
            authorizedHost: scriptPopupHost, scheme: origin.protocol,
            host: origin.host, port: origin.port, current: address)
    }
    @Published private(set) var trackerProtectionEnabled = false
    @Published private(set) var trackerProtectionUpdating = false
    private var trackerRules: WKContentRuleList?
    private var protectionGeneration = UUID()
    private var initialNavigationPending = false

    func setTrackerProtection(_ enabled: Bool) {
        guard !closed, !isPopup, !hasPopup else { return }
        protectionGeneration = UUID()
        let generation = protectionGeneration
        let controller = webView.configuration.userContentController
        if !enabled {
            if let rules = trackerRules { controller.remove(rules) }
            trackerRules = nil
            trackerProtectionEnabled = false
            trackerProtectionUpdating = false
            startInitialNavigationIfNeeded()
            return
        }
        if trackerProtectionEnabled { return }
        trackerProtectionUpdating = true
        WKContentRuleListStore.default().compileContentRuleList(
            forIdentifier: "WFHbook.TrackerRules.v1",
            encodedContentRuleList: applicationBrowserTrackerRulesJSON()
        ) { [weak self] rules, _ in
            Task { @MainActor in
                guard let self, !self.closed, self.protectionGeneration == generation else { return }
                self.trackerProtectionUpdating = false
                if let rules {
                    self.webView.configuration.userContentController.add(rules)
                    self.trackerRules = rules
                    self.trackerProtectionEnabled = true
                } else {
                    self.message = "Optional tracker protection could not be loaded."
                }
                self.startInitialNavigationIfNeeded()
            }
        }
    }

    private func startInitialNavigationIfNeeded() {
        guard !closed, initialNavigationPending else { return }
        initialNavigationPending = false
        loadAddress(originalURL)
    }

    var waitingForPopupDestination: Bool {
        isPopup && applicationBrowserBlankPopupAddress(address)
    }

    func showPopup() {
        guard let popup else { return }
        if popup.window?.isMiniaturized == true { popup.window?.deminiaturize(nil) }
        popup.showWindow(nil)
        popup.window?.makeKeyAndOrderFront(nil)
    }

    func hidePopup() { popup?.window?.orderOut(nil) }

    /// A deliberately opened GET page shares this window's website data store,
    /// including its ephemeral store in private mode. It has no script opener.
    func openSeparatePage(_ url: URL) {
        guard !closed, !isPopup, applicationBrowserURLAllowed(url) else { return }
        guard popup == nil else {
            message = "A separate window is already open. Close it before opening another page."
            showPopup()
            return
        }
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = webView.configuration.websiteDataStore
        let child = ApplicationWebSession(url: url, persistent: persistent,
                                          suppliedConfiguration: configuration, onExternal: onExternal,
                                          onVisit: { _ in })
        // Share the already-compiled optional rule list without sharing a
        // user-content controller or introducing a script bridge.
        if let rules = trackerRules {
            child.webView.configuration.userContentController.add(rules)
            child.trackerProtectionEnabled = true
        }
        child.setZoom(zoom)
        installPopup(child)
        child.navigate(url.absoluteString)
    }

    private func installPopup(_ child: ApplicationWebSession) {
        let token = UUID()
        let controller = ApplicationPopupWindow(session: child) { [weak self] in
            guard let self, self.popupToken == token else { return }
            self.popup = nil
            self.popupToken = nil
            self.hasPopup = false
        }
        popup = controller
        popupToken = token
        hasPopup = true
        showPopup()
    }

    private func permitsPopupNavigation(_ url: URL) -> Bool {
        applicationBrowserURLAllowed(url) ||
            (isPopup && !popupHasCommittedHTTPS && applicationBrowserBlankPopupAddress(url))
    }

    init(url: URL, persistent: Bool, blockTrackers: Bool = false,
         suppliedConfiguration: WKWebViewConfiguration? = nil,
         onExternal: @escaping (URL) -> Void = { _ in },
         onVisit: @escaping (URL) -> Void) {
        originalURL = url
        address = url
        self.persistent = persistent
        self.onVisit = onVisit
        self.onExternal = onExternal
        isPopup = suppliedConfiguration != nil
        let configuration = suppliedConfiguration ?? WKWebViewConfiguration()
        if suppliedConfiguration == nil {
            // Release UI smoke tests must never touch a user's browser cookies.
            configuration.websiteDataStore = persistent && !UITest.on ? .default() : .nonPersistent()
            // Route script requests to the UI delegate, which rejects them
            // unless this specific application window has opted in.
            configuration.preferences.javaScriptCanOpenWindowsAutomatically = true
        }
        webView = WKWebView(frame: .zero, configuration: configuration)
        super.init()
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.allowsBackForwardNavigationGestures = true
        webView.allowsMagnification = true
        observations = [
            webView.observe(\.estimatedProgress, options: [.new]) { [weak self] _, _ in
                Task { @MainActor in self?.refreshState() }
            },
            webView.observe(\.url, options: [.new]) { [weak self] _, _ in
                Task { @MainActor in self?.refreshState() }
            },
            webView.observe(\.title, options: [.new]) { [weak self] _, _ in
                Task { @MainActor in self?.refreshState() }
            }
        ]
        // WebKit itself navigates a new popup to its requested URL. Starting
        // another load here would break opener-based authentication flows.
        if !isPopup && !UITest.on {
            initialNavigationPending = true
            if blockTrackers { setTrackerProtection(true) }
            else { startInitialNavigationIfNeeded() }
        }
    }

    static func clearWebsiteData(completion: @escaping @MainActor () -> Void) {
        WKWebsiteDataStore.default().removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(),
                                                modifiedSince: .distantPast) {
            Task { @MainActor in completion() }
        }
    }

    func shutdown() {
        guard !closed else { return }
        closed = true
        protectionGeneration = UUID()
        initialNavigationPending = false
        popup?.close()
        popup = nil
        popupToken = nil
        hasPopup = false
        retryDownloadToken = nil
        retryDownloadURL = nil
        canRetryDownload = false
        activeDownload?.cancel { _ in }
        activeDownload = nil
        observations.removeAll()
        webView.stopLoading()
        webView.navigationDelegate = nil
        webView.uiDelegate = nil
    }

    func findText(_ text: String, backwards: Bool, completion: @escaping (Bool) -> Void) {
        guard !closed, !text.isEmpty else { completion(false); return }
        let configuration = WKFindConfiguration()
        configuration.backwards = backwards
        configuration.wraps = true
        webView.find(text, configuration: configuration) { result in
            completion(result.matchFound)
        }
    }

    func setZoom(_ value: Double) {
        guard !closed else { return }
        zoom = browserPageZoom(value)
        webView.pageZoom = CGFloat(zoom)
    }

    func stepZoom(_ direction: Int) {
        setZoom(browserNextPageZoom(zoom, direction: direction))
    }

    func reloadPage(ignoreCache: Bool = false) {
        guard !closed, !waitingForPopupDestination else { return }
        initialNavigationPending = false
        if pageFailure || webView.url == nil {
            loadAddress(externalAddress, ignoreCache: ignoreCache)
        } else {
            currentNavigation = ignoreCache ? webView.reloadFromOrigin() : webView.reload()
        }
    }

    func navigate(_ text: String) {
        guard !closed, let url = parsedApplicationBrowserAddress(text) else {
            message = "Enter a valid HTTPS address. Other URL schemes and local destinations are not supported."
            return
        }
        initialNavigationPending = false
        loadAddress(url)
    }

    private func loadAddress(_ url: URL, ignoreCache: Bool = false) {
        guard !closed, applicationBrowserURLAllowed(url) else { return }
        message = nil
        pageFailure = false
        failedAddress = nil
        requestedAddress = url
        httpStatus = nil
        failureCode = nil
        let request = URLRequest(url: url, cachePolicy: ignoreCache ? .reloadIgnoringLocalCacheData : .useProtocolCachePolicy)
        currentNavigation = webView.load(request)
    }

    func retryPage() {
        guard !closed else { return }
        // Retry as a normal GET, never automatically replay a form POST.
        initialNavigationPending = false
        loadAddress(externalAddress)
    }

    func stopPage() {
        initialNavigationPending = false
        currentNavigation = nil
        requestedAddress = nil
        webView.stopLoading()
        refreshState()
        loading = false
    }

    func dismissPageMessage() {
        message = nil
        // Retain the failed destination for deliberate retry and external fallback.
    }

    func cancelDownload() {
        guard downloading else { return }
        retryDownloadToken = nil
        let download = activeDownload
        activeDownload = nil
        downloading = false
        downloadDestination = nil
        canRetryDownload = retryDownloadURL != nil
        downloadStatus = "Download canceled."
        download?.cancel { _ in }
    }

    private func beginDownload(_ download: WKDownload, retryURL: URL? = nil) {
        guard !closed, activeDownload == nil, retryDownloadToken == nil else {
            download.cancel { _ in }
            if !closed { message = "Finish or cancel the current download first." }
            return
        }
        activeDownload = download
        downloading = true
        retryDownloadURL = retryURL
        canRetryDownload = false
        downloadExpectedBytes = nil
        downloadSourceHost = retryURL?.host
        completedDownload = nil
        downloadDestination = nil
        downloadStatus = "Choose where to save the file."
        download.delegate = self
    }

    func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) {
        let request = navigationAction.request
        let retryURL = request.url.flatMap { url in
            browserSeparateGETAllowed(url: url, method: request.httpMethod,
                                      hasBody: request.httpBody != nil || request.httpBodyStream != nil) ? url : nil
        }
        beginDownload(download, retryURL: retryURL)
    }

    func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) {
        beginDownload(download)
    }

    func download(_ download: WKDownload, decideDestinationUsing response: URLResponse,
                  suggestedFilename: String, completionHandler: @escaping (URL?) -> Void) {
        guard !closed, activeDownload === download, let url = response.url,
              applicationBrowserURLAllowed(url), let window = webView.window,
              window.attachedSheet == nil else {
            completionHandler(nil)
            if activeDownload === download {
                activeDownload = nil
                downloading = false
                downloadStatus = "Download unavailable: unsupported destination or another dialog is open."
                canRetryDownload = retryDownloadURL != nil
            }
            return
        }
        downloadSourceHost = url.host
        downloadExpectedBytes = response.expectedContentLength > 0 ? response.expectedContentLength : nil
        let panel = NSSavePanel()
        panel.nameFieldStringValue = safeApplicationDownloadName(suggestedFilename)
        panel.canCreateDirectories = true
        panel.message = "Save a file from " + (url.host ?? "this website") + ". Only open files you trust."
        panel.beginSheetModal(for: window) { [weak self] result in
            guard let self, !self.closed, self.activeDownload === download else {
                completionHandler(nil)
                return
            }
            guard result == .OK, let target = panel.url else {
                completionHandler(nil)
                self.activeDownload = nil
                self.downloading = false
                self.downloadStatus = "Download canceled."
                self.canRetryDownload = self.retryDownloadURL != nil
                return
            }
            // WKDownload requires a destination that does not exist. Never delete
            // an existing user file to make room for a new download.
            guard !FileManager.default.fileExists(atPath: target.path) else {
                completionHandler(nil)
                self.activeDownload = nil
                self.downloading = false
                self.downloadStatus = "Choose a new filename; the existing file was not changed."
                self.canRetryDownload = self.retryDownloadURL != nil
                return
            }
            self.downloadDestination = target
            self.downloadStatus = "Downloading " + target.lastPathComponent + "…"
            completionHandler(target)
        }
    }

    func download(_ download: WKDownload, willPerformHTTPRedirection response: HTTPURLResponse,
                  newRequest request: URLRequest, decisionHandler: @escaping (WKDownload.RedirectPolicy) -> Void) {
        guard !closed, activeDownload === download,
              let url = request.url, applicationBrowserURLAllowed(url) else {
            if activeDownload === download {
                downloadStatus = "Download blocked: unsupported redirect destination."
                retryDownloadURL = nil
                canRetryDownload = false
                activeDownload = nil
                downloading = false
                downloadDestination = nil
            }
            decisionHandler(.cancel)
            return
        }
        decisionHandler(.allow)
    }

    func downloadDidFinish(_ download: WKDownload) {
        guard !closed, activeDownload === download else { return }
        completedDownload = downloadDestination
        if let file = downloadDestination {
            recentDownloads.removeAll { $0.file == file }
            recentDownloads.insert(BrowserCompletedDownload(file: file), at: 0)
            if recentDownloads.count > 20 { recentDownloads.removeLast(recentDownloads.count - 20) }
        }
        downloadStatus = "Download complete."
        retryDownloadURL = nil
        canRetryDownload = false
        downloading = false
        activeDownload = nil
        downloadDestination = nil
    }

    func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
        guard !closed, activeDownload === download else { return }
        canRetryDownload = retryDownloadURL != nil
        downloadStatus = canRetryDownload ? "Download failed. Retry to choose a new destination." : "Download failed. Try the original link again or use your external browser."
        downloading = false
        activeDownload = nil
        downloadDestination = nil
    }

    func goBack() {
        guard let item = webView.backForwardList.backItem else { return }
        goToHistoryItem(item)
    }

    func goForward() {
        guard let item = webView.backForwardList.forwardItem else { return }
        goToHistoryItem(item)
    }

    func goToHistoryItem(_ item: WKBackForwardListItem) {
        guard !closed, applicationBrowserURLAllowed(item.url) else { return }
        initialNavigationPending = false
        requestedAddress = item.url
        failedAddress = nil
        pageFailure = false
        message = nil
        httpStatus = nil
        failureCode = nil
        currentNavigation = webView.go(to: item)
    }

    func refreshState() {
        guard !closed else { return }
        let progress = min(1, max(0, webView.estimatedProgress))
        if loadProgress != progress { loadProgress = progress }
        let title = webView.title ?? ""
        if pageTitle != title { pageTitle = title }
        if let url = webView.url, permitsPopupNavigation(url) {
            if let host = scriptPopupHost, applicationBrowserPopupPermissionHost(url) != host {
                scriptPopupHost = nil
            }
            if address != url { address = url }
        }
        if canGoBack != webView.canGoBack { canGoBack = webView.canGoBack }
        if canGoForward != webView.canGoForward { canGoForward = webView.canGoForward }
        if loading != webView.isLoading { loading = webView.isLoading }
    }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard !closed else { decisionHandler(.cancel); return }
        // Check top-level destinations and new windows, including redirects.
        if action.targetFrame?.isMainFrame != false {
            guard let url = action.request.url else {
                decisionHandler(.cancel)
                return
            }
            if url.scheme?.lowercased() == "mailto" {
                decisionHandler(.cancel)
                guard action.navigationType == .linkActivated, action.sourceFrame.isMainFrame,
                      let recipient = browserMailRecipient(url),
                      let window = webView.window, window.attachedSheet == nil else {
                    message = "Unsupported email link blocked."
                    return
                }
                let alert = NSAlert()
                alert.messageText = "Open your email app?"
                alert.informativeText = "The website requested an email to " + recipient + ". Review the recipient and any draft before sending."
                alert.addButton(withTitle: "Open email app")
                alert.addButton(withTitle: "Cancel")
                alert.beginSheetModal(for: window) { [weak self] result in
                    guard let self, !self.closed, result == .alertFirstButtonReturn else { return }
                    if !NSWorkspace.shared.open(url) { self.message = "Could not open the email app." }
                }
                return
            }
            let explicit = action.navigationType == .linkActivated || action.navigationType == .formSubmitted
            let scriptAllowed = permitsScriptPopup(from: action.sourceFrame)
            let permitted = action.targetFrame == nil
                ? applicationBrowserPopupAllowed(url, userAction: explicit, allowScripts: scriptAllowed)
                : permitsPopupNavigation(url)
            guard permitted else {
                message = "This navigation was blocked. The application browser only opens supported HTTPS addresses."
                decisionHandler(.cancel)
                return
            }
            if action.shouldPerformDownload {
                decisionHandler(.download)
                return
            }
            if action.targetFrame?.isMainFrame == true, !isPopup,
               action.navigationType == .linkActivated, action.sourceFrame.isMainFrame,
               action.modifierFlags.contains(.command) || action.buttonNumber == 2,
               browserSeparateGETAllowed(url: url, method: action.request.httpMethod,
                                         hasBody: action.request.httpBody != nil || action.request.httpBodyStream != nil) {
                decisionHandler(.cancel)
                openSeparatePage(url)
                return
            }
            if action.targetFrame == nil {
                guard !closed, !isPopup, popup == nil else {
                    message = "Separate window blocked. Close the current popup, enable sign-in popups in browser tools, or use your external browser."
                    decisionHandler(.cancel)
                    return
                }
                // Let WebKit call createWebViewWith; never replay the request
                // or replace the original form.
            } else if action.targetFrame?.isMainFrame == true,
                      browserSeparateGETAllowed(url: url, method: action.request.httpMethod,
                                                hasBody: action.request.httpBody != nil || action.request.httpBodyStream != nil) {
                // Retry/external fallback should target a failed link, not the prior successful page.
                requestedAddress = url
            }
        }
        decisionHandler(.allow)
    }

    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        let explicit = navigationAction.navigationType == .linkActivated || navigationAction.navigationType == .formSubmitted
        let scriptAllowed = permitsScriptPopup(from: navigationAction.sourceFrame)
        guard !closed, !isPopup, popup == nil, navigationAction.targetFrame == nil,
              let url = navigationAction.request.url,
              applicationBrowserPopupAllowed(url, userAction: explicit, allowScripts: scriptAllowed) else {
            message = "Separate window blocked. Use your external browser if needed."
            return nil
        }
        // The supplied configuration preserves the opener and the existing
        // website data store, including a private parent's ephemeral session.
        let child = ApplicationWebSession(url: url, persistent: persistent,
                                          suppliedConfiguration: configuration, onExternal: onExternal,
                                          onVisit: { _ in })
        child.setZoom(zoom)
        installPopup(child)
        return child.webView
    }

    func webViewDidClose(_ webView: WKWebView) {
        if isPopup { webView.window?.performClose(nil) }
    }

    func webView(_ webView: WKWebView, decidePolicyFor response: WKNavigationResponse,
                 decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
        guard !closed else { decisionHandler(.cancel); return }
        if response.isForMainFrame {
            guard let url = response.response.url, permitsPopupNavigation(url) else {
                failedAddress = browserRecoveryAddress(reported: nil, requested: requestedAddress, current: address)
                requestedAddress = nil
                currentNavigation = nil
                pageFailure = true
                loading = false
                failureCode = "Unsupported response"
                message = "An unsupported application destination was blocked."
                decisionHandler(.cancel)
                return
            }
            if !response.canShowMIMEType || (response.response as? HTTPURLResponse)?
                .value(forHTTPHeaderField: "Content-Disposition")?
                .lowercased().hasPrefix("attachment") == true {
                decisionHandler(.download)
                return
            }
            httpStatus = (response.response as? HTTPURLResponse)?.statusCode
        }
        decisionHandler(.allow)
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        guard !closed, let navigation else { return }
        currentNavigation = navigation
        message = nil
        failedAddress = nil
        pageFailure = false
        httpStatus = nil
        failureCode = nil
        refreshState()
        loading = true
    }
    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        guard !closed, let navigation, currentNavigation === navigation else { return }
        if let address = webView.url {
            let next = updatedBrowserSiteTrail(recentSiteHosts, committedAddress: address)
            if next != recentSiteHosts { recentSiteHosts = next }
        }
        if isPopup, let url = webView.url, applicationBrowserURLAllowed(url) {
            popupHasCommittedHTTPS = true
        }
        refreshState()
    }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        guard !closed, let navigation, currentNavigation === navigation else { return }
        currentNavigation = nil
        requestedAddress = nil
        failedAddress = nil
        pageFailure = false
        refreshState()
        loading = false
        if let status = httpStatus, let explanation = browserHTTPProblem(status) {
            pageFailure = true
            failedAddress = webView.url.flatMap { applicationBrowserURLAllowed($0) ? $0 : nil }
            message = explanation
        } else if persistent, let url = webView.url {
            onVisit(url)
        }
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        guard !closed else { return }
        failedAddress = externalAddress
        currentNavigation = nil
        requestedAddress = nil
        loading = false
        pageFailure = true
        failureCode = "Web content process stopped"
        message = "The web page stopped responding. Retry or open in your external browser."
    }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { failed(navigation, error) }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { failed(navigation, error) }

    private func failed(_ navigation: WKNavigation?, _ error: Error) {
        guard !closed, let navigation, currentNavigation === navigation else { return }
        currentNavigation = nil
        refreshState()
        let ns = error as NSError
        guard let issue = browserNavigationFailure(error) else {
            requestedAddress = nil
            return
        }
        loading = false
        failedAddress = browserRecoveryAddress(reported: ns.userInfo[NSURLErrorFailingURLErrorKey] as? URL,
                                               requested: requestedAddress, current: address)
        requestedAddress = nil
        pageFailure = true
        failureCode = issue.code
        message = issue.message
    }

    // Interviews and camera/microphone assessments belong in the user's
    // external browser. The embedded app does not request capture privileges.
    func webView(_ webView: WKWebView, requestMediaCapturePermissionFor origin: WKSecurityOrigin,
                 initiatedByFrame frame: WKFrameInfo, type: WKMediaCaptureType,
                 decisionHandler: @escaping (WKPermissionDecision) -> Void) {
        decisionHandler(.deny)
        if !closed {
            message = "Camera and microphone access is disabled in JobPerch. Open this page in your external browser for interviews or assessments."
        }
    }

    // Some application sites use JavaScript alerts for form validation and
    // confirmation. Present them with their actual website origin, never as
    // a JobPerch system or password dialog.
    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
        guard let window = webView.window, !closed, window.attachedSheet == nil else { completionHandler(); return }
        let alert = NSAlert()
        alert.messageText = "Message from " + frame.securityOrigin.host
        alert.informativeText = String(message.prefix(2000))
        alert.addButton(withTitle: "OK")
        alert.beginSheetModal(for: window) { _ in completionHandler() }
    }

    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
        guard let window = webView.window, !closed, window.attachedSheet == nil else { completionHandler(false); return }
        let alert = NSAlert()
        alert.messageText = "Request from " + frame.securityOrigin.host
        alert.informativeText = String(message.prefix(2000))
        alert.addButton(withTitle: "OK")
        alert.addButton(withTitle: "Cancel")
        alert.beginSheetModal(for: window) { result in completionHandler(result == .alertFirstButtonReturn) }
    }

    func webView(_ webView: WKWebView, runOpenPanelWith parameters: WKOpenPanelParameters,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping ([URL]?) -> Void) {
        let origin = frame.securityOrigin
        guard !closed, let window = webView.window, window.attachedSheet == nil,
              let host = browserUploadOriginHost(scheme: origin.protocol, host: origin.host, port: origin.port) else {
            message = "File upload blocked: the requesting website is unsupported or another dialog is open."
            completionHandler(nil)
            return
        }
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = parameters.allowsMultipleSelection
        panel.message = "Choose files to share with " + host + ". Only select documents you intend to send to this website."
        panel.prompt = "Choose files"
        panel.beginSheetModal(for: window) { [weak self] result in
            guard let self, !self.closed else { completionHandler(nil); return }
            completionHandler(result == .OK ? panel.urls : nil)
        }
    }
}

struct ApplicationWebSurface: NSViewRepresentable {
    let session: ApplicationWebSession
    func makeNSView(context: Context) -> WKWebView { session.webView }
    func updateNSView(_ nsView: WKWebView, context: Context) {}
}

struct ApplicationBrowserView: View {
    let job: Job
    @ObservedObject var session: ApplicationWebSession
    @ObservedObject var history: BrowserHistoryStore
    @ObservedObject var bookmarks: BrowserBookmarkStore
    @ObservedObject var applicationProgress: BrowserApplicationProgressStore
    @Environment(AppModel.self) private var model
    let initialShowDetails: Bool
    @State private var showDetails = true
    @State private var focusMode = false
    // Keep the controls compact at every width. Measuring SwiftUI layout and
    // publishing new toolbar state during window constraint updates can abort AppKit.
    private let compactToolbar = true
    @State private var detailWidth: CGFloat = 245
    @State private var dragStartWidth: CGFloat?
    @State private var showHistory = false
    @State private var showBookmarks = false
    @State private var bookmarkQuery = ""
    @State private var bookmarkName = ""
    @State private var historyQuery = ""
    @State private var addressText = ""
    @State private var selectedSuggestionID: String?
    @State private var findGeneration = UUID()
    @State private var showFind = false
    @State private var showApplicationTools = false
    @State private var applicationDrafts = BrowserDraftWorkspace()
    @State private var showSessionInformation = false
    @State private var showCompatibility = false
    @State private var showDownloads = false
    @State private var showChecklist = false
    @State private var showNavigationHistory = false
    @State private var navigationQuery = ""
    @State private var confirmReturnToJob = false
    @State private var confirmPageReset = false
    @State private var pendingPageReset: PageReset = .reload
    @State private var pendingAddressCopy: String?
    @State private var confirmAddressCopy = false
    @State private var confirmAutofill = false
    @State private var autofillMessage = ""
    @State private var showAutofillResult = false
    @State private var autofillPreview: [(String, String)] = []
    @State private var autofillPreviewIDs: [String] = []
    @State private var showAutofillPreview = false
    @State private var pendingAutofillJSON = ""
    @State private var pendingAutofillURL = ""

    private enum PageReset {
        case reload, withoutCache, freshPage
    }

    private func performPageReset(_ action: PageReset) {
        switch action {
        case .reload:
            session.reloadPage()
        case .withoutCache:
            session.reloadPage(ignoreCache: true)
        case .freshPage:
            session.retryPage()
        }
    }

    private func requestPageReset(_ action: PageReset) {
        if model.settings.browserConfirmReload && session.webView.url != nil {
            pendingPageReset = action
            confirmPageReset = true
        } else {
            performPageReset(action)
        }
    }

    private var applicationAutofillValues: [String: String] {
        var values = model.settings.myDetails.filter { !["pitch", "why"].contains($0.key) && !$0.value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        let context = AnswerContext(job: job, profile: model.state.resumeProfile, details: model.settings.myDetails)
        if let profile = model.state.resumeProfile {
            let experience = profile.categories.prefix(3).joined(separator: ", ")
            if !experience.isEmpty { values["experience_summary"] = "Experience in \(experience)." }
            if !profile.skills.isEmpty { values["skills_summary"] = profile.skills.prefix(12).joined(separator: ", ") }
            if !profile.education.isEmpty && profile.education != "unknown" { values["education"] = profile.education }
            if profile.years > 0 { values["years_experience"] = String(profile.years) }
            for question in applicationQuestions {
                let saved = model.settings.answers[question.key]
                let hasPersonalizedSource = saved?.isEmpty == false || (question.key != "customer" && question.key != "setup" && question.key != "availability" && question.key != "salary" && question.key != "leaving")
                if hasPersonalizedSource {
                    values[question.key] = fillAnswer(question, saved: saved, context)
                }
            }
        }
        if let name = values["name"]?.split(whereSeparator: \.isWhitespace), !name.isEmpty {
            values["first_name"] = String(name.first!)
            if name.count > 1 { values["last_name"] = String(name.dropFirst().joined(separator: " ")) }
        }
        if values["pitch"] != nil { values["cover_letter"] = applicationCoverNote(job, details: model.settings.myDetails, resumeSkills: model.state.resumeSkills) }
        return values
    }

    private func autofillApplicationForm() {
        guard let data = try? JSONSerialization.data(withJSONObject: applicationAutofillValues),
              let json = String(data: data, encoding: .utf8) else {
            autofillMessage = "Could not prepare application answers."
            showAutofillResult = true
            return
        }
        let script = """
        (() => {
          const values = \(json);
          const groups = {
            name: ['full name'], first_name: ['first name','given name'], last_name: ['last name','family name','surname'], email: ['email'], phone: ['phone','telephone','mobile'],
            city: ['city','address-level2'], linkedin: ['linkedin'], portfolio: ['portfolio','personal website','personal site','your website','your site'],
            tell: ['about yourself','tell us about yourself','summary'], why_company: ['why do you want','why company'],
            experience_summary: ['relevant experience','describe your experience'], skills_summary: ['skills','expertise'],
            education: ['education','degree'], years_experience: ['years of experience','years experience'], customer: ['difficult customer'],
            strengths: ['greatest strengths','strengths'], why_remote: ['why remote'], setup: ['home office','work space'],
            availability: ['availability','when can you start'], salary: ['salary expectations','pay expectations'],
            leaving: ['why are you leaving'], cover_letter: ['cover letter','cover note']
          };
          const text = e => [e.autocomplete,e.getAttribute('aria-label'),e.getAttribute('aria-describedby'),e.getAttribute('placeholder'),e.name,e.id,e.labels ? [...e.labels].map(x=>x.innerText).join(' ') : '',e.closest('label')?.innerText,e.closest('fieldset')?.querySelector('legend')?.innerText].filter(Boolean).join(' ').toLowerCase().replace(/[_-]+/g,' ').replace(/\\s+/g,' ').trim();
          const excluded = /company|employer|organization|equal employment|gender|ethnicity|race|veteran|disability|citizenship|work authorization|social security|ssn|date of birth|birth date|password|salary history|current salary/;
          const visible = e => {
            const style = getComputedStyle(e);
            return e.getClientRects().length > 0 && style.display !== 'none' && style.visibility !== 'hidden'
              && e.getAttribute('aria-hidden') !== 'true' && !e.closest('[aria-hidden="true"]');
          };
          const preview=[];
          for (const e of document.querySelectorAll('input,textarea,select')) {
            if (e.disabled || e.readOnly || !visible(e) || e.value.trim() || e.tagName !== 'SELECT' && e.type && !['text','email','tel','url','search'].includes(e.type)) continue;
            const label=text(e); if (!label || excluded.test(label) || /company|employer|organization|business|corporate/.test(label) && /website|site|url|domain/.test(label)) continue;
            const autocomplete=(e.autocomplete||'').toLowerCase();
            const key=autocomplete==='given-name'?'first_name':autocomplete==='family-name'?'last_name':autocomplete==='name'?'name':Object.keys(groups).find(k=>groups[k].some(term=>label===term || label.includes(term)));
            if (!key || !values[key]) continue;
            let value=values[key];
            if (e.tagName === 'SELECT') {
              const wanted=values[key].trim().toLowerCase();
              const matches=[...e.options].filter(o=>o.value && (o.text.trim().toLowerCase()===wanted || o.value.trim().toLowerCase()===wanted));
              if (matches.length!==1) continue;
              value=matches[0].text;
            }
            if (!e.dataset.jobperchAutofillId) e.dataset.jobperchAutofillId=crypto.randomUUID();
            preview.push({label:(e.labels?.[0]?.innerText||e.getAttribute('aria-label')||e.placeholder||e.name||key).trim(),value,id:e.dataset.jobperchAutofillId});
          }
          return preview;
        })()
        """
        session.webView.evaluateJavaScript(script, in: nil, in: .page) { result in
            guard case .success(let value) = result else {
                if case .failure(let error) = result { autofillMessage = "Could not fill this page: \(error.localizedDescription)" }
                showAutofillResult = true
                return
            }
            guard let fields = value as? [[String: String]], !fields.isEmpty else {
                autofillMessage = "No matching empty fields were found. Ambiguous dropdown choices are left unchanged."
                showAutofillResult = true
                return
            }
            let valid = fields.compactMap { field -> (String, String, String)? in
                guard let label = field["label"], let value = field["value"], let id = field["id"] else { return nil }
                return (label, value, id)
            }
            autofillPreview = valid.map { ($0.0, $0.1) }
            autofillPreviewIDs = valid.map(\.2)
            pendingAutofillJSON = json
            pendingAutofillURL = session.webView.url?.absoluteString ?? ""
            showAutofillPreview = true
        }
    }

    private func confirmAndFillApplication() {
        guard let data = pendingAutofillJSON.data(using: .utf8),
              let values = try? JSONSerialization.jsonObject(with: data) as? [String: String],
              let valueData = try? JSONSerialization.data(withJSONObject: values),
              let json = String(data: valueData, encoding: .utf8) else { return }
        guard pendingAutofillURL == (session.webView.url?.absoluteString ?? "") else {
            autofillMessage = "The page changed after preview. Preview the fields again before filling."
            showAutofillResult = true
            return
        }
        let candidateList = autofillPreview.enumerated().map { ["id": autofillPreviewIDs.indices.contains($0.offset) ? autofillPreviewIDs[$0.offset] : "", "label": $0.element.0, "value": $0.element.1] }
        guard let candidateData = try? JSONSerialization.data(withJSONObject: candidateList), let candidateJSON = String(data: candidateData, encoding: .utf8) else { return }
        let script = """
        (()=>{const plan=\(candidateJSON),excluded=/company|employer|organization|equal employment|gender|ethnicity|race|veteran|disability|citizenship|work authorization|social security|ssn|date of birth|birth date|password|salary history|current salary/;const visible=e=>{const s=getComputedStyle(e);return e.getClientRects().length>0&&s.display!=='none'&&s.visibility!=='hidden'&&e.getAttribute('aria-hidden')!=='true'&&!e.closest('[aria-hidden="true"]');};const fieldText=e=>[e.autocomplete,e.getAttribute('aria-label'),e.getAttribute('aria-describedby'),e.getAttribute('placeholder'),e.name,e.id,e.labels?[...e.labels].map(x=>x.innerText).join(' '):'',e.closest('label')?.innerText,e.closest('fieldset')?.querySelector('legend')?.innerText].filter(Boolean).join(' ').toLowerCase().replaceAll('_',' ').replaceAll('-',' ').trim();const labelFor=e=>(e.labels?.[0]?.innerText||e.getAttribute('aria-label')||e.placeholder||e.name||'').trim();let filled=0,skipped=0;for(const p of plan){const e=[...document.querySelectorAll('input,textarea,select')].find(x=>x.dataset.jobperchAutofillId===p.id);const text=e?fieldText(e):'';if(!e||e.disabled||e.readOnly||!visible(e)||e.value.trim()||labelFor(e)!==p.label||excluded.test(text)||/company|employer|organization|business|corporate/.test(text)&&/website|site|url|domain/.test(text)){skipped++;continue;}if(e.tagName==='SELECT'){const w=p.value.trim().toLowerCase(),m=[...e.options].filter(o=>o.value&&(o.text.trim().toLowerCase()===w||o.value.trim().toLowerCase()===w));if(m.length!==1){skipped++;continue;}e.value=m[0].value;}else{if(e.type&&!['text','email','tel','url','search'].includes(e.type)){skipped++;continue;}const s=Object.getOwnPropertyDescriptor(Object.getPrototypeOf(e),'value')?.set;if(s)s.call(e,p.value);else e.value=p.value;}e.dispatchEvent(new Event('input',{bubbles:true}));e.dispatchEvent(new Event('change',{bubbles:true}));filled++;}return {filled,skipped,total:plan.length};})()
        """
        session.webView.evaluateJavaScript(script, in: nil, in: .page) { result in
            if case .success(let value) = result, let summary = value as? [String: Int] { autofillMessage = "Filled \(summary["filled"] ?? 0) of \(summary["total"] ?? 0) reviewed field(s); skipped \(summary["skipped"] ?? 0) that became hidden, changed, or no longer matched. Review before submitting." }
            else { autofillMessage = "Could not fill the reviewed fields on this page." }
            showAutofillResult = true
        }
    }
    @State private var findQuery = ""
    @State private var findStatus = ""
    @FocusState private var editingAddress: Bool
    @FocusState private var editingFind: Bool

    private var addressSuggestions: [BrowserAddressSuggestion] {
        guard session.persistent, editingAddress, addressText != session.address.absoluteString else { return [] }
        return browserAddressSuggestions(query: addressText, bookmarks: bookmarks.entries,
                                         history: model.settings.rememberBrowserHistory ? history.entries : [])
    }

    private func moveAddressSelection(_ direction: Int) -> KeyPress.Result {
        let suggestions = addressSuggestions
        guard !suggestions.isEmpty else { return .ignored }
        let current = suggestions.firstIndex { $0.id == selectedSuggestionID }
        if let next = browserSuggestionSelection(current: current, direction: direction, count: suggestions.count) {
            selectedSuggestionID = suggestions[next].id
        }
        return .handled
    }

    private func submitAddress() {
        let suggestions = addressSuggestions
        if let selectedSuggestionID {
            guard let suggestion = suggestions.first(where: { $0.id == selectedSuggestionID }) else {
                self.selectedSuggestionID = nil
                return
            }
            openAddress(suggestion.url)
        } else {
            openAddress(addressText)
        }
    }

    private func openAddress(_ text: String) {
        guard let url = parsedApplicationBrowserAddress(text) else {
            session.message = "Enter a valid HTTPS address or choose a local suggestion."
            return
        }
        editingAddress = false
        selectedSuggestionID = nil
        addressText = url.absoluteString
        session.navigate(url.absoluteString)
    }

    private func cancelAddressEditing() {
        addressText = session.address.absoluteString
        selectedSuggestionID = nil
        editingAddress = false
    }

    private func returnToPage() {
        cancelAddressEditing()
        closeFind()
        session.webView.window?.makeFirstResponder(session.webView)
    }

    private func toggleFocusMode() {
        focusMode.toggle()
        if focusMode {
            closeFind()
            cancelAddressEditing()
        }
    }

    private func closeFind() {
        findGeneration = UUID()
        showFind = false
        editingFind = false
        findStatus = ""
    }

    private func find(backwards: Bool = false) {
        let query = findQuery
        findGeneration = UUID()
        let generation = findGeneration
        guard !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { findStatus = ""; return }
        showFind = true
        findStatus = "Searching…"
        session.findText(query, backwards: backwards) { found in
            guard showFind, findGeneration == generation, findQuery == query else { return }
            findStatus = found ? "Match found" : "No matches"
        }
    }

    @ViewBuilder private var applicationToolbar: some View {
        HStack(spacing: compactToolbar ? 6 : 12) {
            Button {
                session.webView.window?.performClose(nil)
            } label: { Label("Back to jobs", systemImage: "xmark.circle.fill").fixedSize() }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut("w", modifiers: .command)
                .help("Close application browser and return to JobPerch (⌘W)")
            Button {
                session.hidePopup()
                session.webView.window?.orderOut(nil)
                model.returnToJobWorkspace()
            } label: {
                Label("Keep open", systemImage: "rectangle.on.rectangle")
                    .labelStyle(BrowserToolbarLabelStyle(compact: compactToolbar))
            }
                .accessibilityLabel("Keep application open")
                .help("Return to the job list without closing this application or discarding its form")
            if session.hasPopup {
                Button { session.showPopup() } label: {
                    Image(systemName: "rectangle.on.rectangle")
                }.help("Bring the sign-in window forward")
            }
            Button { confirmAutofill = true } label: { Label("Fill application", systemImage: "wand.and.stars") }
                .help("Fill blank, labeled fields with details and drafted answers saved in JobPerch. Nothing will be submitted.")
            if model.openApplicationJobs.count > 1 {
                ApplicationWindowMenu(compact: true)
            }
            Spacer(minLength: 8)
            Button {
                toggleFocusMode()
            } label: {
                Label(focusMode ? "Exit focus" : "Focus", systemImage: focusMode ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                    .labelStyle(BrowserToolbarLabelStyle(compact: compactToolbar))
            }
            .keyboardShortcut("f", modifiers: [.command, .shift])
            .help("Toggle distraction-free application view (⌘⇧F)")
            Button {
                model.openApplicationInExternalBrowser(session.externalAddress, job: job)
            } label: {
                Label("Open in External Browser", systemImage: "arrow.up.right.square")
                    .labelStyle(BrowserToolbarLabelStyle(compact: compactToolbar))
            }
                .accessibilityLabel("Open in external browser")
                .help("Continue in the external browser selected in Settings; form contents and logins may not transfer")
            Button { showChecklist.toggle() } label: {
                Image(systemName: "checklist")
            }
            .help("Application checklist and notes (⌘⇧K)")
            .accessibilityLabel("Application checklist")
            .keyboardShortcut("k", modifiers: [.command, .shift])
            .popover(isPresented: $showChecklist) {
                BrowserApplicationChecklist(job: job, store: applicationProgress)
            }
            Button { showDownloads.toggle() } label: {
                Image(systemName: session.downloading ? "arrow.down.circle.fill" : "arrow.down.circle")
            }
            .keyboardShortcut("d", modifiers: [.command, .shift])
            .help("Downloads for this application (⌘⇧D)")
            .accessibilityLabel("Application downloads")
            .popover(isPresented: $showDownloads) {
                BrowserDownloadsPanel(session: session)
            }
            Button { showApplicationTools.toggle() } label: {
                Image(systemName: "text.bubble")
            }
            .keyboardShortcut("a", modifiers: [.command, .shift])
            .help("Application answers and cover note (⌘⇧A)")
            .accessibilityLabel("Application answer tools")
            .popover(isPresented: $showApplicationTools) {
                BrowserApplicationTools(job: job, workspace: $applicationDrafts)
                    .environment(model)
            }
            Button { model.markApplied(job) } label: {
                Label(model.isApplied(job) ? "Applied" : "Mark applied", systemImage: model.isApplied(job) ? "checkmark.circle.fill" : "checkmark.circle")
                    .labelStyle(BrowserToolbarLabelStyle(compact: compactToolbar))
            }.disabled(model.isApplied(job))
                .help(model.isApplied(job) ? "Already marked applied" : "Mark this job as applied")
                .accessibilityLabel(model.isApplied(job) ? "Already applied" : "Mark applied")
        }
        .controlSize(.regular)
        .padding(.horizontal, 12).padding(.vertical, 9)
        .background(Color.secondary.opacity(0.05))
    }

    @ViewBuilder private var navigationToolbar: some View {
        HStack(spacing: compactToolbar ? 6 : 10) {
            Button { session.goBack() } label: { Image(systemName: "chevron.left") }
                .disabled(!session.canGoBack).help("Back (⌘[)")
                .keyboardShortcut("[", modifiers: .command)
            Button { session.goForward() } label: { Image(systemName: "chevron.right") }
                .disabled(!session.canGoForward).help("Forward (⌘])")
                .keyboardShortcut("]", modifiers: .command)
            Button {
                if session.loading || session.trackerProtectionUpdating { session.stopPage() }
                else { requestPageReset(.reload) }
            } label: { Image(systemName: session.loading || session.trackerProtectionUpdating ? "xmark" : "arrow.clockwise") }
                .help(session.loading || session.trackerProtectionUpdating ? "Stop loading" : "Reload")
            HStack(spacing: 7) {
                Button { showSessionInformation.toggle() } label: {
                    Image(systemName: session.persistent ? "globe" : "eye.slash")
                        .foregroundStyle(.secondary)
                }.buttonStyle(.plain)
                    .help("Website session and privacy information")
                    .popover(isPresented: $showSessionInformation) {
                        VStack(alignment: .leading, spacing: 10) {
                            Label(session.persistent ? "Remembered session" : "Private session",
                                  systemImage: session.persistent ? "globe" : "eye.slash")
                                .font(.sHeadline)
                            let identity = browserSiteIdentity(original: session.originalURL, current: session.address)
                            LabeledContent("Current site") {
                                Text(identity.currentHost ?? "Unknown").textSelection(.enabled)
                            }
                            LabeledContent("Original application") {
                                Text(identity.originalHost ?? "Unknown").textSelection(.enabled)
                            }
                            if let host = identity.currentHost {
                                Button("Copy current domain", systemImage: "doc.on.doc") { copyText(host) }
                                    .help("Copy only the host, without paths, parameters or form information")
                            }
                            if !session.recentSiteHosts.isEmpty {
                                DisclosureGroup("Recent sites in this session") {
                                    VStack(alignment: .leading, spacing: 4) {
                                        ForEach(Array(session.recentSiteHosts.reversed().enumerated()), id: \.offset) { item in
                                            Text(item.element).textSelection(.enabled)
                                        }
                                        Text("Only domain names are shown. This list disappears when this browser closes.")
                                            .font(.sCaption).foregroundStyle(.secondary)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.top, 5)
                                }
                            }
                            Text(session.persistent
                                 ? "Website cookies and storage can persist between application windows. Websites control login expiration."
                                 : "This window uses nonpersistent website storage. History and bookmarks are unavailable.")
                                .font(.sCaption).foregroundStyle(.secondary)
                            Text("Tracker protection: " + (session.trackerProtectionEnabled ? "On" : "Off"))
                                .font(.sCaption)
                            if session.persistent {
                                Button("Open original job privately") { model.applyPrivately(job) }
                                    .help("Open a separate session without copying cookies or form contents")
                            }
                            Text("Website storage is separate from Safari and other external browsers.")
                                .font(.sCaption).foregroundStyle(.secondary)
                            SettingsLink { Text("Manage browser settings…") }
                        }.padding(15).frame(width: 280)
                    }
                TextField("HTTPS address", text: $addressText)
                    .textFieldStyle(.plain).focused($editingAddress)
                    .onSubmit { submitAddress() }
                    .onKeyPress(.downArrow) { moveAddressSelection(1) }
                    .onKeyPress(.upArrow) { moveAddressSelection(-1) }
                    .onExitCommand { cancelAddressEditing() }
                    .accessibilityLabel("Website address")
                if editingAddress && !addressText.isEmpty {
                    Button { addressText = "" } label: { Image(systemName: "xmark.circle.fill") }
                        .buttonStyle(.plain).foregroundStyle(.secondary)
                        .help("Clear address to find a saved page")
                }
                Button { submitAddress() } label: {
                    Image(systemName: "arrow.right.circle")
                }.buttonStyle(.plain).help("Go to address")
            }
            .padding(8)
            .background(Color.secondary.opacity(0.10), in: RoundedRectangle(cornerRadius: 9))
            .overlay {
                RoundedRectangle(cornerRadius: 9)
                    .strokeBorder(editingAddress ? Color.accentColor.opacity(0.8) : Color.secondary.opacity(0.12), lineWidth: editingAddress ? 1.5 : 1)
                    .allowsHitTesting(false)
            }
            .frame(minWidth: 170)
            .layoutPriority(2)
            .help(session.address.absoluteString)
            if !focusMode {
            Button {
                if session.address != session.originalURL || session.webView.url != nil {
                    confirmReturnToJob = true
                } else { session.navigate(session.originalURL.absoluteString) }
            } label: { Image(systemName: "house") }
                .help("Return to the original job application")
                .confirmationDialog("Return to the original application?", isPresented: $confirmReturnToJob) {
                    Button("Return to original page") { session.navigate(session.originalURL.absoluteString) }
                } message: {
                    Text("Unsaved information on the current webpage may be lost.")
                }
            Button { showNavigationHistory.toggle() } label: { Image(systemName: "list.bullet") }
                .disabled(!session.canGoBack && !session.canGoForward)
                .help("Back and forward page list")
                .popover(isPresented: $showNavigationHistory) {
                    let navigation = session.webView.backForwardList
                    let previous = navigation.backList.reversed().filter {
                        browserSessionPageMatches(navigationQuery, title: $0.title, address: $0.url)
                    }
                    let next = navigation.forwardList.filter {
                        browserSessionPageMatches(navigationQuery, title: $0.title, address: $0.url)
                    }
                    let showsCurrent = browserSessionPageMatches(navigationQuery, title: session.pageTitle,
                                                                 address: session.address)
                    VStack(alignment: .leading, spacing: 8) {
                        Text("This window’s pages").font(.sTitle3.bold())
                        TextField("Find by title or domain", text: $navigationQuery)
                            .textFieldStyle(.roundedBorder)
                        ScrollView {
                            VStack(alignment: .leading, spacing: 8) {
                                if previous.isEmpty && next.isEmpty && !showsCurrent {
                                    Text("No matching pages").foregroundStyle(.secondary)
                                }
                                ForEach(Array(previous.enumerated()), id: \.offset) { entry in
                                    Button {
                                        session.goToHistoryItem(entry.element)
                                        showNavigationHistory = false
                                    } label: {
                                        Label(browserSessionPageTitle(entry.element.title, address: entry.element.url, fallback: "Previous page"), systemImage: "arrow.uturn.backward")
                                            .lineLimit(1)
                                    }.buttonStyle(.plain)
                                }
                                if showsCurrent {
                                    Label(browserSessionPageTitle(session.pageTitle, address: session.address, fallback: "Current page"), systemImage: "circle.fill")
                                        .font(.sCallout.bold()).foregroundStyle(Color.accentColor).lineLimit(1)
                                }
                                ForEach(Array(next.enumerated()), id: \.offset) { entry in
                                    Button {
                                        session.goToHistoryItem(entry.element)
                                        showNavigationHistory = false
                                    } label: {
                                        Label(browserSessionPageTitle(entry.element.title, address: entry.element.url, fallback: "Next page"), systemImage: "arrow.uturn.forward")
                                            .lineLimit(1)
                                    }.buttonStyle(.plain)
                                }
                            }.frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }.padding(14).frame(width: 340, height: 280)
                }
            Button {
                bookmarkName = session.address.host ?? ""
                showBookmarks.toggle()
            } label: { Image(systemName: bookmarks.contains(session.address) && session.persistent ? "bookmark.fill" : "bookmark") }
                .disabled(!session.persistent)
                .keyboardShortcut("d", modifiers: .command)
                .help("Browser bookmarks — separate from saved jobs (⌘D)")
                .popover(isPresented: $showBookmarks) {
                    BrowserBookmarksPanel(session: session, bookmarks: bookmarks,
                                          query: $bookmarkQuery, name: $bookmarkName,
                                          isPresented: $showBookmarks)
                }
            Button { showHistory.toggle() } label: { Image(systemName: "clock.arrow.circlepath") }
                .help("Browsing history").disabled(!session.persistent)
                .popover(isPresented: $showHistory) {
                    BrowserHistoryPanel(session: session, history: history, bookmarks: bookmarks,
                                        query: $historyQuery, isPresented: $showHistory)
                }
            Menu {
                Menu("Page zoom") {
                    ForEach(browserPageZoomPresets, id: \.self) { preset in
                        Button {
                            session.setZoom(preset)
                        } label: {
                            Label(browserPageZoomLabel(preset), systemImage: abs(session.zoom - preset) < 0.001 ? "checkmark" : "magnifyingglass")
                        }
                    }
                }
                Button("Zoom in") { session.stepZoom(1) }.disabled(session.zoom >= 2)
                Button("Zoom out") { session.stepZoom(-1) }.disabled(session.zoom <= 0.5)
                Button("Actual size") { session.setZoom(1) }
                Divider()
                if let clean = browserHistoryAddress(session.address), clean != session.address.absoluteString {
                    Button("Copy without query or fragment") { copyText(clean) }
                        .help("Removes parameters and fragments. Check that the shortened link still works.")
                }
                if let plan = browserExactAddressCopyPlan(session.address) {
                    Button("Copy current address") {
                        if plan.requiresConfirmation {
                            pendingAddressCopy = plan.address
                            confirmAddressCopy = true
                        } else { copyText(plan.address) }
                    }
                }
                Button("Open current page separately") { session.openSeparatePage(session.address) }
                    .disabled(session.hasPopup || session.trackerProtectionUpdating)
                Text("Command-click a link to open it separately without leaving the application.")
                Button("Reload without cache") { requestPageReset(.withoutCache) }
                Button("Retry as a fresh page") { requestPageReset(.freshPage) }
                Divider()
                Toggle("Block common trackers", isOn: Binding(
                    get: { session.trackerProtectionEnabled },
                    set: { session.setTrackerProtection($0) }))
                    .disabled(session.trackerProtectionUpdating || session.hasPopup)
                Text("Protection changes apply to subsequent requests. Reload if needed; unsaved form contents may be lost.")
                Toggle("Allow sign-in popups for this website", isOn: Binding(
                    get: { session.allowsScriptPopupsHere },
                    set: { session.setScriptPopupPermission($0) }))
                Text("Popup permission expires when the main page changes host or closes.")
                Divider()
                Button("Website compatibility…") { showCompatibility = true }
                if session.hasPopup {
                    Button("Show sign-in window") { session.showPopup() }
                }
                if session.persistent {
                    Button("Open original job privately") { model.applyPrivately(job) }
                }
                Button("Copy original job link") { copyText(session.originalURL.absoluteString) }
                Button("Open original job in external browser") {
                    model.openApplicationInExternalBrowser(session.originalURL, job: job)
                }
            } label: {
                Text("\(Int((session.zoom * 100).rounded()))%")
            }
                .fixedSize()
                .help("Page zoom and browser tools")
            Button { showDetails.toggle() } label: { Image(systemName: "sidebar.left") }.help("Show or hide job details")
            }
            Button {
                if showFind { closeFind() }
                else { showFind = true; editingFind = true }
            } label: { Image(systemName: "magnifyingglass") }
                .keyboardShortcut("f", modifiers: .command).help("Find on page (⌘F)")
        }
        .padding(12)
    }

    @ViewBuilder private var suggestionPanel: some View {
        if !addressSuggestions.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Local suggestions").font(.sCaption.bold()).foregroundStyle(.secondary)
                    Spacer()
                    Button("Dismiss") { cancelAddressEditing() }
                        .buttonStyle(.plain).font(.sCaption)
                }
                ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                ForEach(addressSuggestions) { item in
                    Button {
                        openAddress(item.url)
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: item.isBookmark ? "bookmark.fill" : "clock")
                                .foregroundStyle(.secondary)
                                .frame(width: 18)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.title).font(.sCallout.weight(.medium)).lineLimit(1)
                                Text(item.url).font(.sCaption).foregroundStyle(.secondary)
                                    .lineLimit(1).truncationMode(.middle)
                            }
                            Spacer(minLength: 0)
                            Image(systemName: "arrow.up.left").foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 4).padding(.horizontal, 6)
                        .background(selectedSuggestionID == item.id ? Color.accentColor.opacity(0.20) : Color.clear,
                                    in: RoundedRectangle(cornerRadius: 6))
                        .contentShape(Rectangle())
                    }.buttonStyle(.plain).help("Open " + item.url)
                        .accessibilityAddTraits(selectedSuggestionID == item.id ? .isSelected : [])
                }
                }
                }.frame(maxHeight: 150)
                Text("↑ ↓ Select · Return Open · Esc Cancel. Suggestions stay on this Mac.")
                    .font(.sCaption2).foregroundStyle(.secondary)
            }
            .padding(10)
            .background(Color.secondary.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
            .padding(.horizontal, 12).padding(.bottom, 8)
        }
    }

    @ViewBuilder private var findPanel: some View {
        if showFind {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Find on page", text: $findQuery)
                    .textFieldStyle(.roundedBorder).focused($editingFind)
                    .onSubmit { find() }
                    .onChange(of: findQuery) { _, _ in
                        findGeneration = UUID()
                        findStatus = ""
                    }
                    .onExitCommand { closeFind() }
                Text(findStatus).font(.sCaption).foregroundStyle(.secondary)
                Button { find(backwards: true) } label: { Image(systemName: "chevron.up") }
                    .disabled(findQuery.isEmpty).help("Previous match")
                Button { find() } label: { Image(systemName: "chevron.down") }
                    .disabled(findQuery.isEmpty).help("Next match")
                Button { closeFind() } label: { Image(systemName: "xmark") }
                    .help("Close find bar")
            }.padding(.horizontal, 12).padding(.bottom, 8)
        }
    }

    @ViewBuilder private var pageStatus: some View {
        if session.loading {
            ProgressView(value: session.loadProgress).progressViewStyle(.linear)
                .accessibilityLabel("Page loading progress")
        }
        HStack {
            Image(systemName: session.persistent ? "globe" : "eye.slash")
            if !session.persistent {
                Text("Private").font(.sCaption.bold()).foregroundStyle(.purple)
            }
            Text(session.pageTitle.isEmpty ? (session.address.host ?? "Application") : session.pageTitle)
                .lineLimit(1)
            Spacer()
            if session.trackerProtectionUpdating {
                ProgressView().controlSize(.small).help("Preparing optional tracker protection")
            } else if session.trackerProtectionEnabled {
                Label("Protection on", systemImage: "shield.lefthalf.filled")
                    .foregroundStyle(.teal)
                    .help("Lightweight rules are enabled, not a count of blocked requests.")
            }
            Text(session.address.host ?? "").font(.sCaption.bold()).lineLimit(1)
        }
        .font(.sCaption).foregroundStyle(.secondary)
        .padding(.horizontal, 12).padding(.bottom, 6)
    }

    @ViewBuilder private var pageNotices: some View {
        if applicationBrowserHostChanged(from: session.originalURL, to: session.address) ||
            applicationBrowserHasInternationalHost(session.address) {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "exclamationmark.shield").foregroundStyle(.orange)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Check the destination: " + (session.address.host ?? "Unknown host"))
                        .font(.sCallout.bold()).textSelection(.enabled)
                    Text("Original application: " + (session.originalURL.host ?? "Unknown host") + ". Hiring services may redirect to another domain. Verify the site before entering passwords or personal information.")
                        .font(.sCaption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }.padding(10).frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.orange.opacity(0.09))
        }
        if let message = session.message {
            HStack {
                Label(message, systemImage: "info.circle").font(.sCallout)
                Spacer()
                if session.pageFailure {
                    Button("Retry") { requestPageReset(.freshPage) }
                    Button("External browser") {
                        model.openApplicationInExternalBrowser(session.externalAddress, job: job)
                    }
                }
                if session.pageFailure {
                    Button("Copy diagnostics") { copyText(session.diagnostics) }
                        .help("Copy host and error status only; no full URL, cookies or form data")
                }
                Button("Dismiss") { session.dismissPageMessage() }
            }.padding(10).background(Color.orange.opacity(0.12))
        }
        if let status = session.downloadStatus {
            HStack(spacing: 8) {
                Image(systemName: "arrow.down.circle")
                Text(status).font(.sCallout)
                Spacer()
                if session.downloading {
                    ProgressView().controlSize(.small)
                    Button("Cancel download") { session.cancelDownload() }
                } else if session.canRetryDownload {
                    Button("Retry download") { session.retryDownload() }
                } else if let file = session.completedDownload {
                    Button("Show in Finder") {
                        NSWorkspace.shared.activateFileViewerSelecting([file])
                    }
                }
                if !session.downloading {
                    Button { session.dismissDownloadStatus() } label: {
                        Image(systemName: "xmark")
                    }.buttonStyle(.plain).help("Dismiss download status")
                }
            }.padding(10).background(Color.accentColor.opacity(0.08))
        }
    }

    @ViewBuilder private var browserContent: some View {
        HStack(spacing: 0) {
            if showDetails && !focusMode {
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        CompanyBadge(name: job.company, size: 44)
                        Text(job.title).font(.sTitle2.bold()).fixedSize(horizontal: false, vertical: true)
                        Text(job.company).font(.sHeadline)
                        if !job.pay.isEmpty { Text(payText(job, model.settings.payDisplay)).foregroundStyle(.green).font(.sHeadline) }
                        if !job.summary.isEmpty { Text(job.summary).font(.sCallout).foregroundStyle(.secondary) }
                        Divider()
                        Button { showChecklist = true } label: {
                            VStack(alignment: .leading, spacing: 5) {
                                Label("Application checklist", systemImage: "checklist").font(.sHeadline)
                                ProgressView(value: Double(applicationProgress.entry(for: job.id).completed.count),
                                             total: Double(BrowserApplicationStep.allCases.count))
                                Text("\(applicationProgress.entry(for: job.id).completed.count) of \(BrowserApplicationStep.allCases.count) checked")
                                    .font(.sCaption).foregroundStyle(.secondary)
                            }.frame(maxWidth: .infinity, alignment: .leading)
                        }.buttonStyle(.plain).help("Open application checklist and notes")
                        Divider()
                        Menu("Copy my details") {
                            ForEach(myDetailFields.filter { !(model.settings.myDetails[$0.key] ?? "").isEmpty }, id: \.key) { field in
                                Button(field.label) { copyText(model.settings.myDetails[field.key] ?? "") }
                            }
                            if myDetailFields.allSatisfy({ (model.settings.myDetails[$0.key] ?? "").isEmpty }) {
                                Text("Add details in Settings")
                            }
                        }
                        Button { showApplicationTools = true } label: {
                            Label("Answers & cover note", systemImage: "text.bubble")
                        }
                        if !model.state.resumeName.isEmpty {
                            Label(model.state.resumeName, systemImage: "doc.text")
                                .font(.sCaption).lineLimit(2)
                                .foregroundStyle(.secondary)
                                .help("Choose the original resume file on your Mac when the website asks for an upload.")
                        }
                        if let verified = model.verified(job) {
                            Label("Employer verification available", systemImage: "checkmark.shield")
                                .font(.sCaption).foregroundStyle(.teal)
                                .help(verified)
                        }
                        Button { if !model.isSaved(job) { model.toggleSaved(job) } } label: {
                            Label(model.isSaved(job) ? "Saved" : "Save job", systemImage: "bookmark")
                        }.disabled(model.isSaved(job))
                        Button { model.markApplied(job) } label: {
                            Label(model.isApplied(job) ? "Marked applied" : "Mark applied", systemImage: "checkmark.circle")
                        }.buttonStyle(.borderedProminent).tint(.green).disabled(model.isApplied(job))
                        Text(session.persistent ? "Website sessions are remembered in JobPerch, separately from external browsers. Websites may expire logins. Open in your external browser if a login, CAPTCHA or download fails." : "Private session. Cookies and history are not retained after closing this window.")
                            .font(.sCaption).foregroundStyle(.secondary)
                    }.padding(16).frame(maxWidth: .infinity, alignment: .leading)
                }.frame(width: detailWidth)
                Rectangle()
                    .fill(Color.secondary.opacity(0.15))
                    .frame(width: 5)
                    .contentShape(Rectangle())
                    .gesture(DragGesture(coordinateSpace: .global)
                        .onChanged { value in
                            if dragStartWidth == nil { dragStartWidth = detailWidth }
                            detailWidth = min(340, max(180, (dragStartWidth ?? detailWidth) + value.translation.width))
                        }
                        .onEnded { _ in dragStartWidth = nil })
                    .onTapGesture(count: 2) { detailWidth = 245 }
                    .accessibilityLabel("Resize job details")
                    .accessibilityAdjustableAction { direction in
                        switch direction {
                        case .increment: detailWidth = min(340, detailWidth + 20)
                        case .decrement: detailWidth = max(180, detailWidth - 20)
                        @unknown default: break
                        }
                    }
                    .help("Drag to resize; double-click to reset")
            }
            ApplicationWebSurface(session: session)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            applicationToolbar
            Divider()
            navigationToolbar
            suggestionPanel
            findPanel
            pageStatus
            pageNotices
            Divider()
            browserContent
        }
        .confirmationDialog("Preview fields for \(job.company)’s application?", isPresented: $confirmAutofill, titleVisibility: .visible) {
            Button("Preview fields") { autofillApplicationForm() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("JobPerch will inspect blank, labeled fields and show proposed values before filling. It never submits the form. \(autofillMessage)")
        }
        .sheet(isPresented: $showAutofillPreview) {
            VStack(alignment: .leading, spacing: 12) {
                Text("Review autofill").font(.title2.bold())
                Text("\(autofillPreview.count) blank fields match. Street addresses, sensitive questions and ambiguous controls stay manual unless a saved value matches. Nothing will be submitted.").foregroundStyle(.secondary)
                if autofillPreview.isEmpty {
                    ContentUnavailableView("No matching fields", systemImage: "checklist", description: Text("No blank, labeled fields are ready to fill."))
                } else {
                    List(Array(autofillPreview.enumerated()), id: \.offset) { _, field in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(field.0).font(.caption.bold())
                            Text(field.1).textSelection(.enabled)
                        }
                    }
                }
                HStack {
                    Button("Cancel", role: .cancel) { showAutofillPreview = false }
                    Spacer()
                    Button("Fill these fields") { showAutofillPreview = false; confirmAndFillApplication() }
                        .buttonStyle(.borderedProminent).disabled(autofillPreview.isEmpty)
                }
            }.padding(20).frame(minWidth: 440, minHeight: 380)
        }
        .alert("Application autofill", isPresented: $showAutofillResult) {
            Button("OK", role: .cancel) {}
        } message: { Text(autofillMessage) }
        .onAppear {
            addressText = session.address.absoluteString
            showDetails = initialShowDetails
        }
        .background {
            Button("") {
                editingAddress = true
                addressText = ""
            }.keyboardShortcut("l", modifiers: .command).hidden()
            Button("") { find() }.keyboardShortcut("g", modifiers: .command).disabled(!showFind).hidden()
            Button("") { find(backwards: true) }.keyboardShortcut("g", modifiers: [.command, .shift]).disabled(!showFind).hidden()
            Button("") { returnToPage() }.keyboardShortcut("l", modifiers: [.command, .shift]).hidden()
            Button("") { requestPageReset(.reload) }.keyboardShortcut("r", modifiers: .command).hidden()
            Button("") { requestPageReset(.withoutCache) }.keyboardShortcut("r", modifiers: [.command, .shift]).hidden()
            Button("") { session.stepZoom(1) }.keyboardShortcut("+", modifiers: .command).hidden()
            Button("") { session.stepZoom(-1) }.keyboardShortcut("-", modifiers: .command).hidden()
            Button("") { session.setZoom(1) }.keyboardShortcut("0", modifiers: .command).hidden()
        }
        .sheet(isPresented: $showCompatibility) {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Label("Website compatibility", systemImage: "wrench.and.screwdriver").font(.sTitle2.bold())
                    Spacer()
                    Button("Done") { showCompatibility = false }
                }
                Text(session.address.host ?? "Application website").font(.sHeadline).textSelection(.enabled)
                if let status = session.httpStatus {
                    Text("HTTP status: \(status)").font(.sCaption).foregroundStyle(.secondary)
                }
                Button("Copy browser diagnostics") { copyText(session.diagnostics) }
                    .help("Copies only host, status and basic browser settings")
                Text("If a portal fails to load or sign in, try these options one at a time. They apply only to this window.")
                    .font(.sCaption).foregroundStyle(.secondary)
                Toggle("Block common trackers", isOn: Binding(
                    get: { session.trackerProtectionEnabled }, set: { session.setTrackerProtection($0) }))
                    .disabled(session.trackerProtectionUpdating || session.hasPopup)
                Toggle("Allow site-requested sign-in popups", isOn: Binding(
                    get: { session.allowsScriptPopupsHere }, set: { session.setScriptPopupPermission($0) }))
                Text("Popup permission is limited to the current HTTPS host and expires when you leave it. No settings disable certificate checks.")
                    .font(.sCaption).foregroundStyle(.secondary)
                if session.trackerProtectionUpdating { ProgressView("Preparing protection…").controlSize(.small) }
                Divider()
                Button("Retry without cache…") {
                    showCompatibility = false
                    DispatchQueue.main.async { requestPageReset(.withoutCache) }
                }.disabled(session.trackerProtectionUpdating)
                Button("Open in external browser") {
                    showCompatibility = false
                    session.openExternally()
                }.disabled(!session.canOpenExternally)
                Text("Reloading may discard unsaved form fields. External browsers use their own cookies and extensions.")
                    .font(.sCaption).foregroundStyle(.secondary)
            }.padding(20).frame(width: 420)
        }
        .confirmationDialog("Reload the application page?", isPresented: $confirmPageReset) {
            Button("Reload page") { performPageReset(pendingPageReset) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Unsaved form information may be lost. A regular reload may ask you to resend a previous request.")
        }
        .confirmationDialog("Copy the full page address?", isPresented: $confirmAddressCopy) {
            Button("Copy full address") {
                if let pendingAddressCopy { copyText(pendingAddressCopy) }
                pendingAddressCopy = nil
            }
            Button("Cancel", role: .cancel) { pendingAddressCopy = nil }
        } message: {
            Text("The address may contain private information. Paste it only where you intend to share it.")
        }
        .onChange(of: addressText) { _, _ in selectedSuggestionID = nil }
        .onChange(of: editingAddress) { _, focused in
            if !focused { selectedSuggestionID = nil }
        }
        .onChange(of: session.address) { _, url in
            findGeneration = UUID()
            findStatus = ""
            if !editingAddress { addressText = url.absoluteString }
        }
        .onChange(of: showHistory) { _, shown in if !shown { historyQuery = "" } }
        .onChange(of: showNavigationHistory) { _, shown in if !shown { navigationQuery = "" } }
        .onChange(of: showBookmarks) { _, shown in if !shown { bookmarkQuery = "" } }
    }
}


/// Switch between live application windows from the browser or the main sidebar.
struct ApplicationWindowMenu: View {
    @Environment(AppModel.self) private var model
    var compact = false
    var body: some View {
        Menu {
            ForEach(model.openApplicationEntries) { entry in
                Button {
                    model.resumeApplication(entry.id)
                } label: {
                    Label(entry.job.title + " · " + entry.job.company + (entry.persistent ? "" : " · Private"),
                          systemImage: entry.persistent ? "globe" : "eye.slash")
                }
            }
            Divider()
            Menu("Close an application") {
                ForEach(model.openApplicationEntries) { entry in
                    Button(entry.job.title + " · " + entry.job.company + (entry.persistent ? "" : " · Private"), role: .destructive) {
                        model.closeApplication(entry.id)
                    }
                }
            }
        } label: {
            Label(compact ? "\(model.openApplicationJobs.count)" : "Open applications (\(model.openApplicationJobs.count))",
                  systemImage: "rectangle.stack")
                .font(.sCallout.weight(.medium))
        }
        .help("Switch to an open application, including forms kept open while browsing jobs")
    }
}


/// Browser bookmarks are deliberate, local saves; private windows cannot add or
/// read them. Store sanitized addresses, not form state, tokens or passwords.
private struct BrowserBookmarksPanel: View {
    @ObservedObject var session: ApplicationWebSession
    @ObservedObject var bookmarks: BrowserBookmarkStore
    @Binding var query: String
    @Binding var name: String
    @Binding var isPresented: Bool
    @State private var error = ""
    @State private var renameID: String?
    @State private var renameText = ""
    @State private var pinnedOnly = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Browser bookmarks", systemImage: "bookmark.fill").font(.sTitle3.bold())
                Spacer()
                Text("\(bookmarks.entries.count)/200").font(.sCaption).foregroundStyle(.secondary)
            }
            if browserHistoryAddress(session.address) != nil {
                HStack {
                    TextField("Bookmark name", text: $name).textFieldStyle(.roundedBorder)
                    Button(bookmarks.contains(session.address) ? "Update" : "Add page") {
                        if bookmarks.save(session.address, name: name) { error = "" }
                        else { error = "Could not save bookmark." }
                    }.buttonStyle(.borderedProminent)
                }
            } else {
                Text("This address cannot be saved because it may contain authentication information.")
                    .font(.sCaption).foregroundStyle(.secondary)
            }
            TextField("Search bookmarks", text: $query).textFieldStyle(.roundedBorder)
            Toggle("Pinned only", isOn: $pinnedOnly)
                .toggleStyle(.checkbox)
            if let id = renameID {
                HStack {
                    TextField("New bookmark name", text: $renameText).textFieldStyle(.roundedBorder)
                        .onSubmit { renameBookmark(id) }
                    Button("Save") { renameBookmark(id) }
                        .disabled(renameText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    Button("Cancel") { renameID = nil }
                }
            }
            let matches = matchingBrowserBookmarks(bookmarks.entries, query: query, pinnedOnly: pinnedOnly)
            if matches.isEmpty {
                Text(bookmarks.entries.isEmpty ? "Bookmark a career portal to revisit it later." : "No matching bookmarks.")
                    .foregroundStyle(.secondary)
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 10) {
                        ForEach(matches) { item in
                            HStack {
                                Button {
                                    session.navigate(item.url)
                                    isPresented = false
                                } label: {
                                    VStack(alignment: .leading, spacing: 3) {
                                        HStack(spacing: 5) {
                                            if item.isPinned { Image(systemName: "pin.fill").foregroundStyle(.orange).font(.sCaption) }
                                            Text(item.name).font(.sHeadline).lineLimit(1)
                                        }
                                        Text(item.url).font(.sCaption).foregroundStyle(.secondary)
                                            .lineLimit(1).truncationMode(.middle)
                                    }.frame(maxWidth: .infinity, alignment: .leading)
                                }.buttonStyle(.plain)
                                Menu {
                                    Button(item.isPinned ? "Unpin" : "Pin to top") {
                                        error = bookmarks.edit(item.id, pinned: !item.isPinned) ? "" : "Could not update bookmark."
                                    }
                                    Button("Rename…") { renameID = item.id; renameText = item.name }
                                    Button("Copy address") { copyText(item.url) }
                                    Button("Open separately") {
                                        if let url = URL(string: item.url) {
                                            session.openSeparatePage(url)
                                            isPresented = false
                                        }
                                    }.disabled(session.hasPopup || session.trackerProtectionUpdating)
                                    Divider()
                                    Button("Remove bookmark", role: .destructive) {
                                        if !bookmarks.remove(item.id) { error = "Could not remove bookmark." }
                                        else if renameID == item.id { renameID = nil }
                                    }
                                } label: {
                                    Image(systemName: "ellipsis.circle")
                                }.menuStyle(.borderlessButton)
                                    .help("Bookmark actions")
                                    .accessibilityLabel("Actions for " + item.name)
                            }
                        }
                    }
                }
            }
            if !error.isEmpty { Text(error).font(.sCaption).foregroundStyle(.red) }
            Text("Saved only on this Mac. Query strings and fragments are omitted, so some application links may need to be reopened from the original job.")
                .font(.sCaption).foregroundStyle(.secondary)
        }.padding(16).frame(width: 410, height: 460)
    }

    private func renameBookmark(_ id: String) {
        guard !renameText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        if bookmarks.edit(id, name: renameText) { renameID = nil; error = "" }
        else { error = "Could not rename bookmark." }
    }
}


/// A single toolbar control keeps its identity and keyboard shortcut as the
/// window resizes; narrow windows display icons rather than clipped titles.
private struct BrowserToolbarLabelStyle: LabelStyle {
    let compact: Bool
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 5) {
            configuration.icon
            if !compact { configuration.title.lineLimit(1) }
        }.fixedSize(horizontal: true, vertical: false)
    }
}
