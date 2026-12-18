import Foundation

public let browserPageZoomPresets: [Double] = [0.5, 0.67, 0.75, 0.9, 1, 1.1, 1.25, 1.5, 1.75, 2]

public func browserPageZoom(_ value: Double) -> Double {
    guard value.isFinite else { return 1 }
    return min(2, max(0.5, value))
}

/// Keeps visible and accessible zoom percentages consistent across browser surfaces.
public func browserPageZoomLabel(_ value: Double) -> String {
    "\(Int((browserPageZoom(value) * 100).rounded()))%"
}

public func browserNextPageZoom(_ value: Double, direction: Int) -> Double {
    let current = browserPageZoom(value)
    if direction > 0 {
        return browserPageZoomPresets.first(where: { $0 > current + 0.001 }) ?? 2
    }
    if direction < 0 {
        return browserPageZoomPresets.last(where: { $0 < current - 0.001 }) ?? 0.5
    }
    return current
}
