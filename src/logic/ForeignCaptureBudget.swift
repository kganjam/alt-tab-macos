import Foundation

/// Pure policy behind `ScreenCaptureGuard.admit`: which of the tiles in view AltTab may capture while another app holds
/// a capture stream.
///
/// What hurt on 2026-11-09 was the amount: each open captured 16 tiles and then every other window (~250), 40-55 a
/// second. But a stream says nothing about its weight, and one can be held for days: on 2026-12-27 23:07 Codex's
/// Computer Use began one of a single Safari window and never ended it, and with only the selected window let through
/// every other tile kept its old picture (REL-121). So each tile in view is captured once per opening, `burst` at once
/// and `perSec` after that; what is refused is asked about again while the switcher is open.
struct ForeignCaptureBudget {
    struct Candidate {
        let wid: UInt32
        /// When its thumbnail was captured; 0: it has none.
        let capturedAt: Double
    }

    var burst = 32.0
    var perSec = 4.0
    /// A picture younger than this is new enough, also when the switcher was opened after it.
    var minAgeSec = 5.0
    var selectedMinAgeSec = 2.0

    private var tokens = Double.infinity
    private var refilledAt = 0.0
    private var openedAt = 0.0
    /// When each window was let through since the switcher opened: its capture may be on its way, or yield nothing.
    private var askedAt = [UInt32: Double]()

    init() {}

    /// The switcher opened: every picture taken before is to be replaced. What the last opening asked for may never have
    /// been captured, since closing drops what still waits.
    mutating func begin(now: Double) {
        openedAt = now
        askedAt.removeAll(keepingCapacity: true)
    }

    /// The windows to capture: the selected one, whatever the budget, then at most `atMost` others, those not asked for
    /// yet first, the oldest pictures first.
    mutating func admit(_ candidates: [Candidate], selected: UInt32?, atMost: Int = .max, now: Double) -> [UInt32] {
        tokens = min(burst, tokens + max(0, now - refilledAt) * perSec)
        refilledAt = now
        var admitted = candidates.filter { $0.wid == selected && isDue($0, selectedMinAgeSec, now) }.map { $0.wid }
        tokens = max(0, tokens - Double(admitted.count))
        let others = candidates.filter { $0.wid != selected && isDue($0, minAgeSec, now) }
            .sorted { (askedAt[$0.wid] ?? 0, $0.capturedAt) < (askedAt[$1.wid] ?? 0, $1.capturedAt) }
            .prefix(min(atMost, Int(tokens)))
        tokens -= Double(others.count)
        admitted += others.map { $0.wid }
        admitted.forEach { askedAt[$0] = now }
        return admitted
    }

    private func isDue(_ candidate: Candidate, _ minAge: Double, _ now: Double) -> Bool {
        candidate.capturedAt < openedAt && now - candidate.capturedAt >= minAge && now - (askedAt[candidate.wid] ?? 0) >= minAge
    }
}
