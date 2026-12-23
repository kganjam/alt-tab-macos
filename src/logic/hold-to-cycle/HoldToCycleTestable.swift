import Foundation

enum HoldToCycleDirection {
    case next
    case previous
}

/// Pace of a hold: nothing until the key has been down `minHoldMs`, then one step, then steps whose rate
/// climbs linearly from `startPerSec` to `maxPerSec` windows per second over the following `rampMs`.
struct HoldToCycleCurve {
    static let slowestPerSec = 0.2
    static let fastestPerSec = 60.0
    let minHoldMs: Double
    let rampMs: Double
    let startPerSec: Double
    let maxPerSec: Double

    init(minHoldMs: Int, rampMs: Int, startPerSec: Double, maxPerSec: Double) {
        self.minHoldMs = Double(max(minHoldMs, 0))
        self.rampMs = Double(max(rampMs, 0))
        self.maxPerSec = min(max(maxPerSec, HoldToCycleCurve.slowestPerSec), HoldToCycleCurve.fastestPerSec)
        self.startPerSec = min(max(startPerSec, HoldToCycleCurve.slowestPerSec), self.maxPerSec)
    }

    func stepsPerSec(heldMs: Double) -> Double {
        let progress = rampMs > 0 ? min(max((heldMs - minHoldMs) / rampMs, 0), 1) : 1
        return startPerSec + (maxPerSec - startPerSec) * progress
    }

    func msUntilNextStep(heldMs: Double) -> Double {
        guard heldMs >= minHoldMs else { return minHoldMs - heldMs }
        return 1000 / stepsPerSec(heldMs: heldMs)
    }
}

class HoldToCycleTestable {
    static let maxLateMs = 150.0
    static let toleranceMs = 5.0

    /// A step needs proof that the key stayed down since its press, which reading it "down" now is not:
    /// on 2026-12-22 three fast taps during a 500ms main-thread stall read as one hold (the timer ran before
    /// the queued key-ups and saw a later tap's key down) and stepped a window too far. So no key may have
    /// gone up and no modifier may have changed since the press, and a late timer proves nothing.
    static func holdIsUnbroken(heldMs: Double, lateMs: Double, msSinceKeyUp: Double, msSinceModifierChange: Double) -> Bool {
        lateMs <= maxLateMs && msSinceKeyUp >= heldMs - toleranceMs && msSinceModifierChange >= heldMs - toleranceMs
    }

    /// Which way a hold cycles, from the keys that are down right now; nil ends the hold.
    /// The hold modifier alone never cycles (REL-075). Previous wins when both are down (⌘⇧⇥ with previous = ⇧).
    static func direction(holdIsDown: Bool, nextIsDown: Bool, previousIsDown: Bool) -> HoldToCycleDirection? {
        guard holdIsDown else { return nil }
        if previousIsDown { return .previous }
        return nextIsDown ? .next : nil
    }
}
