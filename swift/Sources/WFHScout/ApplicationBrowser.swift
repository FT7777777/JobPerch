import SwiftUI
import AppKit
import WebKit
import ScoutCore

/// Each application gets its own native window and temporary website session.
/// No page scripting bridge, credential injection, or automatic form submission.
@MainActor
final class ApplicationBrowserWindow: NSWindowController, NSWindowDelegate {
    private let onClose: () -> Void
    init(job: Job, url: URL, model: AppModel, onClose: @escaping () -> Void) {
        self.onClose = onClose
        let session = ApplicationWebSession(url: url)
        let content = ApplicationBrowserView(job: job, session: session)
            .environment(model).modifier(AppLook(s: model.settings))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1050, height: 780),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable],
                              backing: .buffered, defer: false)
        window.title = "Apply · " + job.company
        window.minSize = NSSize(width: 740, height: 520)
        window.isReleasedWhenClosed = false
        window.contentViewController = NSHostingController(rootView: content)
        window.center()
        super.init(window: window)
        window.delegate = self
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func windowWillClose(_ notification: Notification) {
        // Keep the controller alive until this delegate callback returns.
        let close = onClose
        DispatchQueue.main.async { close() }
    }
}

@MainActor
final class ApplicationWebSession: NSObject, ObservableObject, WKNavigationDelegate, WKUIDelegate {
    let webView: WKWebView
    let originalURL: URL
    @Published private(set) var address: URL
    @Published private(set) var canGoBack = false
    @Published private(set) var canGoForward = false
    @Published private(set) var loading = false
    @Published var message: String?

    init(url: URL) {
        originalURL = url
        address = url
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        webView = WKWebView(frame: .zero, configuration: configuration)
        super.init()
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.load(URLRequest(url: url))
    }

    func refreshState() {
        if let url = webView.url, applicationBrowserURLAllowed(url) { address = url }
        canGoBack = webView.canGoBack
        canGoForward = webView.canGoForward
        loading = webView.isLoading
    }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        // Check top-level destinations and new windows, including redirects.
        if action.targetFrame?.isMainFrame != false {
            guard let url = action.request.url, applicationBrowserURLAllowed(url) else {
                message = "This navigation was blocked. The application browser only opens supported HTTPS addresses."
                decisionHandler(.cancel)
                return
            }
            if action.targetFrame == nil {
                decisionHandler(.cancel)
                webView.load(action.request)
                return
            }
        }
        decisionHandler(.allow)
    }

    func webView(_ webView: WKWebView, decidePolicyFor response: WKNavigationResponse,
                 decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
        if response.isForMainFrame {
            guard let url = response.response.url, applicationBrowserURLAllowed(url) else {
                message = "An unsupported application destination was blocked."
                decisionHandler(.cancel)
                return
            }
            if !response.canShowMIMEType {
                message = "This file cannot be displayed here. Open in Safari to download it."
                decisionHandler(.cancel)
                return
            }
        }
        decisionHandler(.allow)
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        message = nil
        refreshState()
        loading = true
    }
    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) { refreshState() }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { refreshState(); loading = false }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { failed(error) }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { failed(error) }

    private func failed(_ error: Error) {
        refreshState()
        loading = false
        if (error as NSError).code != NSURLErrorCancelled {
            message = "The page could not be loaded. Try again or open in Safari."
        }
    }

    func webView(_ webView: WKWebView, runOpenPanelWith parameters: WKOpenPanelParameters,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping ([URL]?) -> Void) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = parameters.allowsMultipleSelection
        panel.message = "Choose files to upload to this application."
        if let window = webView.window {
            panel.beginSheetModal(for: window) { result in completionHandler(result == .OK ? panel.urls : nil) }
        } else { completionHandler(nil) }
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
    @Environment(AppModel.self) private var model
    @State private var showDetails = true

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Button { session.webView.goBack() } label: { Image(systemName: "chevron.left") }
                    .disabled(!session.canGoBack).help("Back")
                Button { session.webView.goForward() } label: { Image(systemName: "chevron.right") }
                    .disabled(!session.canGoForward).help("Forward")
                Button {
                    if session.loading { session.webView.stopLoading(); session.refreshState() }
                    else if session.webView.url == nil { session.webView.load(URLRequest(url: session.originalURL)) }
                    else { session.webView.reload() }
                } label: { Image(systemName: session.loading ? "xmark" : "arrow.clockwise") }
                    .help(session.loading ? "Stop loading" : "Reload")
                HStack(spacing: 7) {
                    Image(systemName: "globe").foregroundStyle(.secondary)
                    Text(session.address.host ?? "").font(.sHeadline).lineLimit(1)
                    Text(session.address.absoluteString).font(.sCaption).foregroundStyle(.secondary).lineLimit(1)
                        .truncationMode(.middle).textSelection(.enabled)
                    Spacer(minLength: 0)
                }
                .padding(8).background(Color.secondary.opacity(0.10), in: RoundedRectangle(cornerRadius: 9))
                .help(session.address.absoluteString)
                Button { showDetails.toggle() } label: { Image(systemName: "sidebar.left") }.help("Show or hide job details")
                Button { model.openApplicationInSafari(session.address, job: job) } label: {
                    Label("Open in Safari", systemImage: "safari")
                }.buttonStyle(.borderedProminent)
            }
            .padding(12)
            if session.loading { ProgressView().progressViewStyle(.linear) }
            if let message = session.message {
                HStack {
                    Label(message, systemImage: "info.circle").font(.sCallout)
                    Spacer()
                    Button("Dismiss") { session.message = nil }
                }.padding(10).background(Color.orange.opacity(0.12))
            }
            Divider()
            HStack(spacing: 0) {
                if showDetails {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 14) {
                            CompanyBadge(name: job.company, size: 44)
                            Text(job.title).font(.sTitle2.bold()).fixedSize(horizontal: false, vertical: true)
                            Text(job.company).font(.sHeadline)
                            if !job.pay.isEmpty { Text(payText(job, model.settings.payDisplay)).foregroundStyle(.green).font(.sHeadline) }
                            if !job.summary.isEmpty { Text(job.summary).font(.sCallout).foregroundStyle(.secondary) }
                            Divider()
                            Menu("Copy my details") {
                                ForEach(myDetailFields.filter { !(model.settings.myDetails[$0.key] ?? "").isEmpty }, id: \.key) { field in
                                    Button(field.label) { copyText(model.settings.myDetails[field.key] ?? "") }
                                }
                                if myDetailFields.allSatisfy({ (model.settings.myDetails[$0.key] ?? "").isEmpty }) {
                                    Text("Add details in Settings")
                                }
                            }
                            Button { copyText(coverNote(job, model)); model.tally(Counter.coverNotes) } label: { Label("Copy cover note", systemImage: "doc.on.doc") }
                            Button { if !model.isSaved(job) { model.toggleSaved(job) } } label: {
                                Label(model.isSaved(job) ? "Saved" : "Save job", systemImage: "bookmark")
                            }.disabled(model.isSaved(job))
                            Button { model.markApplied(job) } label: {
                                Label(model.isApplied(job) ? "Marked applied" : "Mark applied", systemImage: "checkmark.circle")
                            }.buttonStyle(.borderedProminent).tint(.green).disabled(model.isApplied(job))
                            Text("Separate temporary browser session. Safari extensions and sign-ins are not shared. Open in Safari if a login, CAPTCHA or download fails.")
                                .font(.sCaption).foregroundStyle(.secondary)
                        }.padding(16).frame(maxWidth: .infinity, alignment: .leading)
                    }.frame(width: 245)
                    Divider()
                }
                ApplicationWebSurface(session: session)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }
}
