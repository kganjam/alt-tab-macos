import Foundation

/// Pure policy behind `ScreenCaptureGuard.admit`: which windows AltTab may still capture while another app holds a
/// capture stream, with the switcher open.
///
/// What hurt on 2026-11-09 was the amount: each open captured 16 tiles and then every other window (~250), 40-55 a
/// second. But a stream says nothing about its weight, and one can be held for days: on 2026-12-27 23:07 Codex's
/// Computer Use began one of a single Safari window and never ended it, and with only the selected window let through
/// every other tile kept its old picture (REL-121). So the tiles in view are still captured, within a budget: `burst`
/// at once and `perSec` after that, a tile captured less than `minAgeSec` ago left alone. When our captures themselves
/// say WindowServer is behind, only the selected window is captured.
struct ForeignCaptureBudget {
    struct Candidate {
        let wid: UInt32
        /// When its thumbnail was captured; 0: it has none.
        let capturedAt: Double
        /// Whether its tile is in view now.
        let isInView: Bool
    }

    var burst = 32.0
    var perSec = 4.0
    var minAgeSec = 5.0
    /// No window is asked for again sooner than this, the selected one included, which has no other limit.
    var minIntervalSec = 2.0

    private var tokens = Double.infinity
    private var refilledAt = 0.0
    /// When each window was last let through: one that never yields a picture must not use up every budget, and one
    /// whose capture is on its way is not asked for twice.
    private var askedAt = [UInt32: Double]()

    init() {}

    /// The windows to capture, the most wanted first: the selected one, tiles in view before the others, among them
    /// those without a picture, then the oldest pictures.
    mutating func admit(_ candidates: [Candidate], selected: UInt32?, isUnderPressure: Bool, now: Double) -> [UInt32] {
        refill(now)
        var admitted = [UInt32]()
        if let selected, candidates.contains(where: { $0.wid == selected }), now - (askedAt[selected] ?? 0) >= minIntervalSec {
            admitted.append(selected)
            tokens = max(0, tokens - 1)
        }
        if !isUnderPressure {
            let due = candidates.filter { $0.wid != selected && isDue($0, now) }.sorted(by: isWantedMore)
            for candidate in due.prefix(Int(tokens)) {
                admitted.append(candidate.wid)
                tokens -= 1
            }
        }
        admitted.forEach { askedAt[$0] = now }
        return admitted
    }

    private mutating func refill(_ now: Double) {
        tokens = min(burst, tokens + max(0, now - refilledAt) * perSec)
        refilledAt = now
        askedAt = askedAt.filter { now - $0.value < 600 }
    }

    private func isDue(_ candidate: Candidate, _ now: Double) -> Bool {
        now - candidate.capturedAt >= minAgeSec && now - (askedAt[candidate.wid] ?? 0) >= minIntervalSec
    }

    private func isWantedMore(_ a: Candidate, _ b: Candidate) -> Bool {
        if a.isInView != b.isInView { return a.isInView }
        return age(a) < age(b)
    }

    /// Without a picture, when it was last tried: a window that yields none waits its turn like the others.
    private func age(_ candidate: Candidate) -> Double {
        candidate.capturedAt > 0 ? candidate.capturedAt : askedAt[candidate.wid] ?? 0
    }
}
