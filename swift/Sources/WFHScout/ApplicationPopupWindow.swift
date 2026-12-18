import SwiftUI
import AppKit
import WebKit
import ScoutCore

/// A bounded child window for sign-in and employer portal flows. The parent
/// owns this controller and closes it when the application is closed.
@MainActor
final class ApplicationPopupWindow: NSWindowController, NSWindowDelegate {
    private let session: ApplicationWebSession
    private let onClose: () -> Void
    private var confirmingClose = false

    init(session: ApplicationWebSession, onClose: @escaping () -> Void) {
        self.session = session
        self.onClose = onClose
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 800, height: 650),
                              styleMask: [.titled, .closable, .resizable, .miniaturizable],
                              backing: .buffered, defer: false)
        window.identifier = NSUserInterfaceItemIdentifier("WFHbook.ApplicationPopup")
        window.title = session.persistent ? "Application website — separate window" : "Private application — separate window"
        window.minSize = NSSize(width: 480, height: 380)
        window.isReleasedWhenClosed = false
        let host = NSHostingController(rootView: ApplicationPopupView(session: session))
        host.sizingOptions = []  // Keep the separate browser's AppKit frame independent of SwiftUI content.
        window.contentViewController = host
        window.center()
        super.init(window: window)
        window.delegate = self
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        guard session.downloading else { return true }
        guard !confirmingClose, sender.attachedSheet == nil else { return false }
        confirmingClose = true
        let alert = NSAlert()
        alert.messageText = "Close and cancel the download?"
        alert.informativeText = "An active download will be canceled."
        alert.addButton(withTitle: "Keep open")
        alert.addButton(withTitle: "Close window")
        alert.beginSheetModal(for: sender) { [weak self, weak sender] result in
            self?.confirmingClose = false
            if result == .alertSecondButtonReturn { sender?.close() }
        }
        return false
    }

    func windowWillClose(_ notification: Notification) {
        session.shutdown()
        // Keep this controller alive until the delegate callback returns.
        let callback = onClose
        DispatchQueue.main.async { callback() }
    }
}

private struct ApplicationPopupView: View {
    @ObservedObject var session: ApplicationWebSession
    @State private var showDownloads = false
    @State private var confirmRetry = false

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button { session.webView.window?.performClose(nil) } label: {
                    Label("Close window", systemImage: "xmark.circle")
                }.buttonStyle(.borderedProminent).keyboardShortcut("w", modifiers: .command)
                Button { showDownloads.toggle() } label: {
                    Image(systemName: "arrow.down.circle")
                }.help("Downloads for this window")
                    .keyboardShortcut("d", modifiers: [.command, .shift])
                    .popover(isPresented: $showDownloads) {
                        BrowserDownloadsPanel(session: session)
                    }
                Button { session.openExternally() } label: {
                    Image(systemName: "arrow.up.right.square")
                }.disabled(!session.canOpenExternally)
                    .help("Open this page in your preferred external browser")
                    .accessibilityLabel("Open in external browser")
                Menu {
                    Button("Zoom in") { session.stepZoom(1) }.disabled(session.zoom >= 2)
                    Button("Zoom out") { session.stepZoom(-1) }.disabled(session.zoom <= 0.5)
                    Button("Actual size") { session.setZoom(1) }
                    Divider()
                    ForEach(browserPageZoomPresets, id: \.self) { preset in
                        Button("\(Int((preset * 100).rounded()))%") { session.setZoom(preset) }
                    }
                } label: {
                    Text("\(Int((session.zoom * 100).rounded()))%")
                }.help("Page zoom")
                Spacer()
                Text(session.waitingForPopupDestination ? "Waiting for sign-in site" : (session.address.host ?? "Website"))
                    .font(.headline).lineLimit(1).textSelection(.enabled)
            }.padding(12)
            HStack(spacing: 8) {
                Button { session.webView.goBack() } label: { Image(systemName: "chevron.left") }
                    .disabled(!session.canGoBack).help("Back")
                    .keyboardShortcut("[", modifiers: .command)
                Button { session.webView.goForward() } label: { Image(systemName: "chevron.right") }
                    .disabled(!session.canGoForward).help("Forward")
                    .keyboardShortcut("]", modifiers: .command)
                Button {
                    if session.loading { session.stopPage() }
                    else { confirmRetry = true }
                } label: { Image(systemName: session.loading ? "xmark" : "arrow.clockwise") }
                    .disabled(session.waitingForPopupDestination)
                    .help(session.loading ? "Stop" : "Retry page")
                Text(session.address.absoluteString).font(.caption)
                    .lineLimit(1).truncationMode(.middle).textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button { copyText(session.address.absoluteString) } label: { Image(systemName: "doc.on.doc") }
                    .help("Copy page address").disabled(session.waitingForPopupDestination)
            }.padding(.horizontal, 12)
                .confirmationDialog("Retry this page?", isPresented: $confirmRetry) {
                    Button("Retry page") { session.retryPage() }
                } message: {
                    Text("Unsaved information may be lost. The page will be requested again without replaying a form submission.")
                }
            Label(session.waitingForPopupDestination
                  ? "Waiting for an HTTPS destination. Do not enter credentials on a blank page."
                  : "Verify the website before entering credentials. Your original application remains open.",
                  systemImage: "exclamationmark.shield")
                .font(.caption).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading).padding(12)
            if session.loading { ProgressView(value: session.loadProgress).progressViewStyle(.linear) }
            if let message = session.message {
                VStack(alignment: .leading, spacing: 8) {
                    Text(message).font(.callout).foregroundStyle(.orange)
                    HStack {
                        if session.pageFailure && session.canOpenExternally {
                            Button("Retry…") { confirmRetry = true }
                            Button("External browser") { session.openExternally() }
                            Button("Copy diagnostics") { copyText(session.diagnostics) }
                        }
                        Spacer()
                        Button("Dismiss") { session.dismissPageMessage() }
                    }
                }.padding(8)
            }
            if let status = session.downloadStatus {
                HStack {
                    Text(status).font(.caption)
                    Spacer()
                    if session.downloading {
                        Button("Cancel") { session.cancelDownload() }
                    } else if session.canRetryDownload {
                        Button("Retry download") { session.retryDownload() }
                    } else if let file = session.completedDownload {
                        Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([file]) }
                    }
                    if !session.downloading {
                        Button { session.dismissDownloadStatus() } label: {
                            Image(systemName: "xmark")
                        }.buttonStyle(.plain).help("Dismiss download status")
                    }
                }.padding(8)
            }
            Divider()
            ApplicationWebSurface(session: session)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background {
            Button("") { session.stepZoom(1) }.keyboardShortcut("+", modifiers: .command).hidden()
            Button("") { session.stepZoom(-1) }.keyboardShortcut("-", modifiers: .command).hidden()
            Button("") { session.setZoom(1) }.keyboardShortcut("0", modifiers: .command).hidden()
        }
    }
}
