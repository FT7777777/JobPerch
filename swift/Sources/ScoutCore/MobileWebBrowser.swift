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
    @Published private(set) var trackerActive = false
    @Published private(set) var trackerSetupFailed = false
    @Published var completedNavigation = 0
    private(set) var lastCompletedAddress: URL?
    @Published private(set) var recentSiteHosts: [String] = []
    private var currentNavigation: WKNavigation?
    private var requestedAddress: URL?
    private var failedAddress: URL?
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
        if !blockTrackers { ready = true; navigate(start); return }
        prepareTrackerProtection()
    }

    func prepareTrackerProtection() {
        guard !ready else { return }
        trackerSetupFailed = false
        failure = ""
        busy = true
        WKContentRuleListStore.default().compileContentRuleList(forIdentifier: "JobPerch.trackers.v1",
            encodedContentRuleList: applicationBrowserTrackerRulesJSON()) { [weak self] rules, _ in
            guard let self else { return }
            guard let rules else {
                self.busy = false
                self.trackerSetupFailed = true
                self.failure = "Tracker protection could not start. Retry or continue without it for this session."
                return
            }
            self.web.configuration.userContentController.add(rules)
            self.trackerActive = true
            self.ready = true
            self.navigate(self.start)
        }
    }

    func continueWithoutTrackerProtection() {
        guard trackerSetupFailed, !ready else { return }
        trackerSetupFailed = false
        ready = true
        navigate(start)
    }

    func navigate(_ url: URL, ignoringCache: Bool = false) {
        guard ready, applicationBrowserURLAllowed(url) else { return }
        failure = ""
        failureCode = nil
        httpStatus = nil
        failedAddress = nil
        requestedAddress = url
        // A deliberate reload or retry starts a clean GET, not a form resubmission.
        let cachePolicy: URLRequest.CachePolicy = ignoringCache ? .reloadIgnoringLocalCacheData : .useProtocolCachePolicy
        currentNavigation = web.load(URLRequest(url: url, cachePolicy: cachePolicy))
    }

    func back() { if let item = web.backForwardList.backItem { go(to: item) } }
    func forward() { if let item = web.backForwardList.forwardItem { go(to: item) } }
    func go(to item: WKBackForwardListItem) {
        guard applicationBrowserURLAllowed(item.url) else { return }
        requestedAddress = item.url
        failedAddress = nil
        failure = ""
        failureCode = nil
        httpStatus = nil
        currentNavigation = web.go(to: item)
    }
    func stop() {
        currentNavigation = nil
        requestedAddress = nil
        web.stopLoading()
        sync()
        busy = false
    }

    var recoveryAddress: URL {
        browserRecoveryAddress(reported: failedAddress, requested: requestedAddress, current: current) ?? start
    }

    var diagnosticHost: String? {
        browserDiagnosticHost(current: current, failed: failure.isEmpty ? nil : failedAddress)
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        guard let navigation else { return }
        currentNavigation = navigation
        failedAddress = nil
        httpStatus = nil
        failureCode = nil
        failure = ""
    }

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        guard let navigation, currentNavigation === navigation, let address = webView.url else { return }
        let next = updatedBrowserSiteTrail(recentSiteHosts, committedAddress: address)
        if next != recentSiteHosts { recentSiteHosts = next }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        guard let navigation, currentNavigation === navigation else { return }
        currentNavigation = nil
        sync()
        requestedAddress = nil
        busy = false
        if let status = httpStatus, let explanation = browserHTTPProblem(status) {
            failure = explanation
            failedAddress = webView.url.flatMap { applicationBrowserURLAllowed($0) ? $0 : nil }
        } else if failure.isEmpty, let finished = webView.url, applicationBrowserURLAllowed(finished) {
            failedAddress = nil
            lastCompletedAddress = finished
            completedNavigation &+= 1
        }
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
                requestedAddress = url
                failedAddress = nil
                currentNavigation = webView.load(action.request)
            } else { failure = "Popup blocked. Try opening the application in Safari." }
            return
        }
        requestedAddress = url
        failedAddress = nil
        failure = ""
        decisionHandler(.allow)
    }

    func webView(_ webView: WKWebView, decidePolicyFor response: WKNavigationResponse,
                 decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
        guard response.isForMainFrame else { decisionHandler(.allow); return }
        guard let url = response.response.url, applicationBrowserURLAllowed(url), response.canShowMIMEType else {
            failedAddress = browserRecoveryAddress(reported: response.response.url, requested: requestedAddress, current: current)
            requestedAddress = nil
            currentNavigation = nil
            busy = false
            failureCode = "Unsupported response"
            failure = "This page or file cannot be displayed here. Open it in your external browser."
            decisionHandler(.cancel)
            return
        }
        if let http = response.response as? HTTPURLResponse {
            httpStatus = http.statusCode
            failure = browserHTTPProblem(http.statusCode) ?? ""
            failedAddress = failure.isEmpty ? nil : url
        }
        decisionHandler(.allow)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        reportFailure(navigation, error)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        reportFailure(navigation, error)
    }

    private func reportFailure(_ navigation: WKNavigation?, _ error: Error) {
        guard let navigation, currentNavigation === navigation else { return }
        currentNavigation = nil
        sync()
        let underlying = error as NSError
        guard let issue = browserNavigationFailure(error) else {
            requestedAddress = nil
            return
        }
        failedAddress = browserRecoveryAddress(reported: underlying.userInfo[NSURLErrorFailingURLErrorKey] as? URL,
                                               requested: requestedAddress, current: current)
        requestedAddress = nil
        busy = false
        failure = issue.message
        failureCode = issue.code
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        failedAddress = recoveryAddress
        currentNavigation = nil
        requestedAddress = nil
        busy = false
        failure = "The web page stopped responding. Retry or open in your external browser."
        failureCode = "Web content process stopped"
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
    @AppStorage("jobperch.applicationAutofill") private var applicationAutofill = Data()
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
    @State private var pinnedBookmarksOnly = false
    @State private var editingBookmark: BrowserBookmark?
    @State private var bookmarkName = ""
    @State private var showBookmarkEditor = false
    @State private var address = ""
    @State private var addressError = ""
    @State private var pendingPageReset: PageReset?
    @State private var confirmPageReset = false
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

    private func autofillCurrentApplication() {
        guard let values = try? JSONSerialization.jsonObject(with: applicationAutofill) as? [String: String],
              let data = try? JSONSerialization.data(withJSONObject: values),
              let json = String(data: data, encoding: .utf8), !values.isEmpty else {
            autofillMessage = "Open Cover note and answers from the job page first to prepare your résumé-based details."
            showAutofillResult = true
            return
        }
        let script = """
        (() => {
          const values=\(json), groups={name:['full name'],first_name:['first name','given name'],last_name:['last name','family name','surname'],email:['email'],phone:['phone','telephone','mobile'],city:['city','address-level2'],linkedin:['linkedin'],portfolio:['portfolio','personal website','personal site','your website','your site'],tell:['about yourself','tell us about yourself','summary'],why_company:['why do you want','why company'],experience_summary:['relevant experience','describe your experience'],skills_summary:['skills','expertise'],education:['education','degree'],years_experience:['years of experience','years experience'],customer:['difficult customer'],strengths:['greatest strengths','strengths'],why_remote:['why remote'],setup:['home office','work space'],availability:['availability','when can you start'],salary:['salary expectations','pay expectations'],leaving:['why are you leaving'],cover_letter:['cover letter','cover note']};
          const excluded=/company|employer|organization|equal employment|gender|ethnicity|race|veteran|disability|citizenship|work authorization|social security|ssn|date of birth|birth date|password|salary history|current salary/;
          const label=e=>[e.autocomplete,e.getAttribute('aria-label'),e.getAttribute('aria-describedby'),e.placeholder,e.name,e.id,e.labels?[...e.labels].map(x=>x.innerText).join(' '):'',e.closest('label')?.innerText,e.closest('fieldset')?.querySelector('legend')?.innerText].filter(Boolean).join(' ').toLowerCase().replace(/[_-]+/g,' ').replace(/\\s+/g,' ').trim(), preview=[];
          for(const e of document.querySelectorAll('input,textarea,select')){if(e.disabled||e.readOnly||e.value.trim()||(e.tagName!=='SELECT'&&e.type&&!['text','email','tel','url','search'].includes(e.type)))continue;const l=label(e);if(!l||excluded.test(l)||(/company|employer|organization|business|corporate/.test(l)&&/website|site|url|domain/.test(l)))continue;const a=(e.autocomplete||'').toLowerCase(),k=a==='given-name'?'first_name':a==='family-name'?'last_name':a==='name'?'name':Object.keys(groups).find(k=>groups[k].some(x=>l===x||l.includes(x)));if(!k||!values[k])continue;let v=values[k];if(e.tagName==='SELECT'){const w=v.trim().toLowerCase(),m=[...e.options].filter(o=>o.value&&(o.text.trim().toLowerCase()===w||o.value.trim().toLowerCase()===w));if(m.length!==1)continue;v=m[0].text;}if(!e.dataset.jobperchAutofillId)e.dataset.jobperchAutofillId=crypto.randomUUID();preview.push({label:(e.labels?.[0]?.innerText||e.getAttribute('aria-label')||e.placeholder||e.name||k).trim(),value:v,id:e.dataset.jobperchAutofillId});}return preview;
        })()
        """
        session.web.evaluateJavaScript(script, in: nil, in: .page) { result in
            guard case .success(let value) = result else {
                if case .failure(let error) = result { autofillMessage = "Could not fill this page: \(error.localizedDescription)" }
                showAutofillResult = true
                return
            }
            guard let fields = value as? [[String: String]], !fields.isEmpty else { autofillMessage = "No matching empty fields were found. Ambiguous dropdown choices are left unchanged."; showAutofillResult = true; return }
            let valid = fields.compactMap { field -> (String,String,String)? in guard let label=field["label"], let value=field["value"], let id=field["id"] else { return nil }; return (label,value,id) }
            autofillPreview = valid.map { ($0.0,$0.1) }
            autofillPreviewIDs = valid.map(\.2)
            pendingAutofillJSON = json
            pendingAutofillURL = session.web.url?.absoluteString ?? ""
            showAutofillPreview = true
        }
    }

    private func confirmAndFillApplication() {
        guard let data = pendingAutofillJSON.data(using: .utf8), let values = try? JSONSerialization.jsonObject(with: data) as? [String:String], let encoded = try? JSONSerialization.data(withJSONObject: values), let json = String(data: encoded, encoding: .utf8) else { return }
        guard pendingAutofillURL == (session.web.url?.absoluteString ?? "") else { autofillMessage = "The page changed after preview. Preview the fields again before filling."; showAutofillResult = true; return }
        let candidates = autofillPreview.enumerated().map { ["id": autofillPreviewIDs.indices.contains($0.offset) ? autofillPreviewIDs[$0.offset] : "", "label": $0.element.0, "value": $0.element.1] }
        guard let candidateData = try? JSONSerialization.data(withJSONObject: candidates), let candidateJSON = String(data: candidateData, encoding: .utf8) else { return }
        let script = """
        (()=>{const plan=\(candidateJSON);let filled=0,skipped=0;for(const p of plan){const e=[...document.querySelectorAll('input,textarea,select')].find(x=>x.dataset.jobperchAutofillId===p.id);if(!e||e.disabled||e.readOnly||e.value.trim()){skipped++;continue;}if(e.tagName==='SELECT'){const w=p.value.trim().toLowerCase(),m=[...e.options].filter(o=>o.value&&(o.text.trim().toLowerCase()===w||o.value.trim().toLowerCase()===w));if(m.length!==1){skipped++;continue;}e.value=m[0].value;}else{if(e.type&&!['text','email','tel','url','search'].includes(e.type)){skipped++;continue;}const s=Object.getOwnPropertyDescriptor(Object.getPrototypeOf(e),'value')?.set;if(s)s.call(e,p.value);else e.value=p.value;}e.dispatchEvent(new Event('input',{bubbles:true}));e.dispatchEvent(new Event('change',{bubbles:true}));filled++;}return {filled,skipped,total:plan.length};})()
        """
        session.web.evaluateJavaScript(script, in: nil, in: .page) { result in
            if case .success(let value) = result, let summary=value as? [String:Int] { autofillMessage = "Filled \(summary["filled"] ?? 0) of \(summary["total"] ?? 0) reviewed field(s); skipped \(summary["skipped"] ?? 0) that changed or no longer matched. Review before submitting." } else { autofillMessage = "Could not fill the reviewed fields." }
            showAutofillResult = true
        }
    }

    private var privateCompanionAddress: URL? {
        privateApplicationCompanionAddress(original: session.start, alreadyPrivate: temporary)
    }

    private var actions: some View {
        Menu {
            Button("Fill application", systemImage: "wand.and.stars") {
                confirmAutofill = true
            }.disabled(!session.ready || session.busy)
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
            Button("Open externally", systemImage: "arrow.up.right.square") {
                openURL(session.failure.isEmpty ? session.current : session.recoveryAddress)
            }
            Button("Copy browser diagnostics", systemImage: "stethoscope") {
                let report = browserDiagnosticSummary(host: session.diagnosticHost,
                    status: session.httpStatus, failureCode: session.failureCode,
                    privateSession: temporary, trackerProtection: session.trackerActive)
                if temporary { copyLocalText(report) }
                else { UIPasteboard.general.string = report }
            }
            if let plan = browserExactAddressCopyPlan(session.current) {
                Button("Copy full page address", systemImage: "link") {
                    if plan.requiresConfirmation {
                        pendingAddressCopy = plan.address
                        confirmAddressCopy = true
                    } else { copyLocalText(plan.address) }
                }
            }
            if let address = browserHistoryAddress(session.current) {
                Button("Copy link without parameters", systemImage: "doc.on.doc") {
                    if temporary { copyLocalText(address) }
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

    private func copyLocalText(_ text: String) {
        UIPasteboard.general.setItems([["public.utf8-plain-text": text]],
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
        if session.trackerActive { return "On" }
        if session.ready { return "Off for this session" }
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
                        Button("Copy current domain", systemImage: "doc.on.doc") { copyLocalText(host) }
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
        let matches = matchingBrowserBookmarks(saved, query: bookmarkQuery, pinnedOnly: pinnedBookmarksOnly)
        return NavigationStack {
            List {
                Toggle("Pinned only", isOn: $pinnedBookmarksOnly)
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
                        Button("Copy address", systemImage: "doc.on.doc") { copyLocalText(item.url) }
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
            session.go(to: item)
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
            Button("Back", systemImage: "chevron.left") { session.back() }.disabled(!session.canBack)
            Spacer()
            Button("Forward", systemImage: "chevron.right") { session.forward() }.disabled(!session.canForward)
            Spacer()
            Button(session.busy ? "Stop" : "Reload", systemImage: session.busy ? "xmark" : "arrow.clockwise") {
                if session.busy { session.stop() }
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
                    if session.trackerSetupFailed {
                        Button("Retry tracker protection") { session.prepareTrackerProtection() }
                        Button("Continue without tracker protection") { session.continueWithoutTrackerProtection() }
                        Button("Open externally") { openURL(session.start) }
                    } else if session.ready {
                        Button("Retry page", systemImage: "arrow.clockwise") {
                            requestReset(.reload)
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
            guard let finished = session.lastCompletedAddress,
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
        .sheet(isPresented: $showBookmarks, onDismiss: { bookmarkQuery = ""; pinnedBookmarksOnly = false }) {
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
                if let pendingAddressCopy { copyLocalText(pendingAddressCopy) }
                pendingAddressCopy = nil
            }
            Button("Cancel", role: .cancel) { pendingAddressCopy = nil }
        } message: {
            Text("The address may contain private information. It stays on this device’s clipboard for up to two minutes.")
        }
        .sheet(isPresented: $showAutofillPreview) {
            NavigationStack {
                Group {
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
                }
                .navigationTitle("Review autofill")
                .navigationBarTitleDisplayMode(.inline)
                .safeAreaInset(edge: .bottom) {
                    Text("\(autofillPreview.count) blank fields match. Street addresses, sensitive questions and ambiguous controls stay manual unless a saved value matches. Nothing will be submitted.")
                        .font(.footnote).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading).padding()
                }
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { showAutofillPreview = false } }
                    ToolbarItem(placement: .confirmationAction) { Button("Fill") { showAutofillPreview = false; confirmAndFillApplication() }.disabled(autofillPreview.isEmpty) }
                }
            }
            .presentationDetents([.medium, .large])
        }
        .alert("Application autofill", isPresented: $showAutofillResult) {
            Button("OK", role: .cancel) {}
        } message: { Text(autofillMessage) }
        .interactiveDismissDisabled()
    }
}
#endif
