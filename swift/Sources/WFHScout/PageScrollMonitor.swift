import SwiftUI
import AppKit
import ScoutCore

/// Observes ordinary wheel/trackpad input only in the active detail page.
/// It never consumes an event or changes a scroll view's native scrolling physics.
struct PageScrollMonitor: NSViewRepresentable {
    var pullEnabled = false
    var pullSensitivity: PullSearchSensitivity = .deliberate
    var onPull: (Double) -> Void = { _ in }
    var onRefresh: () -> Void = {}
    var onDirection: (Bool) -> Void

    func makeNSView(context: Context) -> PageScrollProbe {
        let view = PageScrollProbe(frame: .zero)
        view.onDirection = onDirection
        view.configurePull(enabled: pullEnabled, sensitivity: pullSensitivity)
        view.onPull = onPull
        view.onRefresh = onRefresh
        return view
    }

    func updateNSView(_ nsView: PageScrollProbe, context: Context) {
        nsView.onDirection = onDirection
        nsView.configurePull(enabled: pullEnabled, sensitivity: pullSensitivity)
        nsView.onPull = onPull
        nsView.onRefresh = onRefresh
    }

    static func dismantleNSView(_ nsView: PageScrollProbe, coordinator: ()) {
        nsView.stop()
    }
}

final class PageScrollProbe: NSView {
    var onDirection: ((Bool) -> Void)?
    private var monitor: Any?
    private var intent = PageHeaderScrollIntent()
    private var pull = PullSearchIntent()
    private weak var pullScrollView: NSScrollView?
    private var pullEnabled = false
    private var emittedProgress = 0.0
    private var pullSensitivity: PullSearchSensitivity = .deliberate
    var onPull: ((Double) -> Void)?
    var onRefresh: (() -> Void)?

    func configurePull(enabled: Bool, sensitivity: PullSearchSensitivity) {
        guard enabled != pullEnabled || sensitivity != pullSensitivity else { return }
        pullEnabled = enabled
        pullSensitivity = sensitivity
        pull = PullSearchIntent(sensitivity: sensitivity)
        pullScrollView = nil
        emittedProgress = 0
    }

    private func publishPull(_ progress: Double) {
        // Quantize before invoking SwiftUI, rather than on every scroll event.
        let stepped = (progress * 20).rounded(.down) / 20
        guard stepped != emittedProgress else { return }
        emittedProgress = stepped
        onPull?(stepped)
    }

    private func cancelPull() {
        if pull.active { pull.cancel() }
        publishPull(0)
        pullScrollView = nil
    }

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
        pull.cancel()
        pullScrollView = nil
        emittedProgress = 0
    }

    private func observe(_ event: NSEvent) {
        guard let window, event.window === window,
              let root = window.contentView else { intent.reset(); cancelPull(); return }
        // Once started, keep the gesture attached to its original scroll view.
        // Diagonal motion may cross a row, control or the edge of the page.
        let captured = pull.active && !event.phase.contains(.began) ? pullScrollView : nil
        guard captured != nil || bounds.contains(convert(event.locationInWindow, from: nil)) else {
            intent.reset(); cancelPull(); return
        }
        // Momentum belongs to the preceding gesture. A new deliberate upward
        // gesture should reveal the header, not fight an old downward fling.
        guard event.momentumPhase.isEmpty else { cancelPull(); return }
        if event.phase.contains(.began) { intent.reset() }
        var scroll: NSScrollView? = captured
        if scroll == nil {
            let point = root.superview?.convert(event.locationInWindow, from: nil) ?? event.locationInWindow
            var target = root.hitTest(point)
            while let view = target {
                if let candidate = view as? NSScrollView { scroll = candidate; break }
                target = view.superview
            }
        }
        // Ignore small nested editors and horizontal controls.
        guard let scroll, let document = scroll.documentView,
              scroll.contentView.bounds.height >= min(180, bounds.height * 0.45) else {
            intent.reset()
            cancelPull()
            return
        }

        // Refresh requires a phased, precise trackpad gesture that STARTS at
        // the top, not a fling from farther down the list or a mouse-wheel tick.
        if pullEnabled && event.hasPreciseScrollingDeltas {
            if event.phase.contains(.began) {
                let visible = scroll.documentVisibleRect
                // SwiftUI lists add a top inset for their first row. Allow that
                // inset, while the gesture still has to pass the full intent threshold.
                let topTolerance = max(CGFloat(32), scroll.contentInsets.top + 12)
                let atTop = document.isFlipped
                    ? visible.minY <= document.bounds.minY + topTolerance
                    : visible.maxY >= document.bounds.maxY - topTolerance
                cancelPull()
                pull.begin(atTop: atTop, timestamp: event.timestamp)
                if pull.active { pullScrollView = scroll }
            }
            if pull.active && pullScrollView !== scroll { cancelPull() }
            if event.phase.contains(.cancelled) {
                cancelPull()
            } else if event.phase.contains(.ended) {
                let shouldRefresh = pull.release(timestamp: event.timestamp)
                pullScrollView = nil
                publishPull(0)
                if shouldRefresh { onRefresh?() }
            } else if pull.active && (event.phase.contains(.began) || event.phase.contains(.changed)) {
                let deltas = PullSearchScrollDelta(
                    vertical: Double(event.scrollingDeltaY),
                    horizontal: Double(event.scrollingDeltaX),
                    invertedFromDevice: event.isDirectionInvertedFromDevice
                )
                let progress = pull.update(vertical: deltas.vertical,
                                           horizontal: deltas.horizontal,
                                           timestamp: event.timestamp)
                publishPull(progress)
            }
        } else {
            cancelPull()
        }

        // Keep the header steady during a recognized pull, avoiding layout shifts.
        if pull.active {
            intent.reset()
            return
        }
        guard document.bounds.height > scroll.contentView.bounds.height + 1 else {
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
