import SwiftUI
import AppKit
import ScoutCore

/// Observes ordinary wheel/trackpad input only in the active detail page.
/// It never consumes an event or changes a scroll view's native scrolling physics.
struct PageScrollMonitor: NSViewRepresentable {
    var onDirection: (Bool) -> Void

    func makeNSView(context: Context) -> PageScrollProbe {
        let view = PageScrollProbe(frame: .zero)
        view.onDirection = onDirection
        return view
    }

    func updateNSView(_ nsView: PageScrollProbe, context: Context) {
        nsView.onDirection = onDirection
    }

    static func dismantleNSView(_ nsView: PageScrollProbe, coordinator: ()) {
        nsView.stop()
    }
}

final class PageScrollProbe: NSView {
    var onDirection: ((Bool) -> Void)?
    private var monitor: Any?
    private var intent = PageHeaderScrollIntent()

    // A background probe must not intercept clicks, drags or scrolling.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        stop()
        guard window != nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            self?.observe(event)
            return event
        }
    }

    func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        intent.reset()
    }

    private func observe(_ event: NSEvent) {
        guard let window, event.window === window,
              bounds.contains(convert(event.locationInWindow, from: nil)),
              let root = window.contentView else { intent.reset(); return }
        // Momentum belongs to the preceding gesture. A new deliberate upward
        // gesture should reveal the header, not fight an old downward fling.
        guard event.momentumPhase.isEmpty else { return }
        if event.phase.contains(.began) { intent.reset() }
        let point = root.superview?.convert(event.locationInWindow, from: nil) ?? event.locationInWindow
        var target = root.hitTest(point)
        var scroll: NSScrollView?
        while let view = target {
            if let candidate = view as? NSScrollView { scroll = candidate; break }
            target = view.superview
        }
        // Ignore small nested editors, horizontal controls and non-scrollable pages.
        guard let scroll, let document = scroll.documentView,
              scroll.contentView.bounds.height >= min(180, bounds.height * 0.45),
              document.bounds.height > scroll.contentView.bounds.height + 1 else {
            intent.reset()
            return
        }
        let factor: Double = event.hasPreciseScrollingDeltas ? 1 : 12
        if let show = intent.update(vertical: Double(event.scrollingDeltaY) * factor,
                                    horizontal: Double(event.scrollingDeltaX) * factor) {
            onDirection?(show)
        }
        if event.phase.contains(.ended) || event.phase.contains(.cancelled) { intent.reset() }
    }
}
