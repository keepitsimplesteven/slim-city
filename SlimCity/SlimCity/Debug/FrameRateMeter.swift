#if DEBUG && canImport(UIKit)
import UIKit

/// Measures the frame rate of the live screen with a display link (task 6.6,
/// R25.9). DEBUG builds only. Not verified headless: it needs a real display.
@MainActor
final class FrameRateMeter: NSObject {
    struct Result {
        let seconds: Double
        let frames: Int
        let averageFPS: Double
        /// The average over the slowest 1 percent of frames.
        let worstOnePercentFPS: Double
    }

    private var link: CADisplayLink?
    private var last: CFTimeInterval = 0
    private var deltas: [Double] = []

    func measure(seconds: Double) async -> Result {
        deltas = []
        last = 0
        let link = CADisplayLink(target: self, selector: #selector(tick(_:)))
        link.add(to: .main, forMode: .common)
        self.link = link
        try? await Task.sleep(for: .seconds(seconds))
        link.invalidate()
        self.link = nil
        let total = deltas.reduce(0, +)
        let sorted = deltas.sorted(by: >)
        let worstCount = max(1, sorted.count / 100)
        let worst = sorted.prefix(worstCount).reduce(0, +) / Double(worstCount)
        return Result(
            seconds: total, frames: deltas.count,
            averageFPS: total > 0 ? Double(deltas.count) / total : 0,
            worstOnePercentFPS: worst > 0 ? 1 / worst : 0)
    }

    @objc private func tick(_ link: CADisplayLink) {
        if last > 0 { deltas.append(link.timestamp - last) }
        last = link.timestamp
    }
}

enum DeviceInfo {
    /// "iPhone19,4" style model id.
    static var model: String {
        var info = utsname()
        uname(&info)
        return withUnsafePointer(to: &info.machine) {
            $0.withMemoryRebound(to: CChar.self, capacity: 1) { String(cString: $0) }
        }
    }
}
#endif
