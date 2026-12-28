import Cocoa

/// The last focus asked of each app, and whether the app has done it (REL-120). Any thread.
///
/// A busy app does what it is asked in turn, seconds late, also what AltTab gave up waiting for. Asked again
/// meanwhile, it has one more to do after the user has moved on, and macOS follows the window back to its Desktop.
enum AppRequests {
    private struct Ask {
        let id: Int
        let at: CFAbsoluteTime
        /// When it was last asked again for the same switch.
        let againAt: CFAbsoluteTime?
        var answeredAt: CFAbsoluteTime?
        var toldWaiting = false
    }

    private static let lock = NSLock()
    private static var asks = [pid_t: Ask]()
    private static var lastId = 0
    private static let queue = DispatchQueue(label: "appAnswers", qos: .userInitiated, attributes: .concurrent)
    /// Longer than a native target is looked after (2.5 s).
    private static let patience = 3.0

    /// A focus goes out to the app. `again`: for a switch it was already asked for.
    @discardableResult
    static func sent(_ pid: pid_t, again: Bool = false) -> Int {
        withLock {
            lastId += 1
            let now = CFAbsoluteTimeGetCurrent()
            asks[pid] = Ask(id: lastId, at: now, againAt: again ? now : nil)
            return lastId
        }
    }

    /// After the last accessibility message of the request `id`: a read that changes nothing. The app takes these
    /// messages in turn, so its answer means that it has done the ones before.
    static func awaitAnswer(_ pid: pid_t, _ id: Int) {
        queue.async {
            let app = AXUIElementCreateApplication(pid)
            AXUIElementSetMessagingTimeout(app, Float(patience))
            var focused: AnyObject?
            let error = AXUIElementCopyAttributeValue(app, kAXFocusedWindowAttribute as CFString, &focused)
            let ask: Ask? = withLock {
                guard asks[pid]?.id == id else { return nil }
                // whatever it says: an app that takes no such message would else never be asked again
                asks[pid]?.answeredAt = CFAbsoluteTimeGetCurrent()
                return asks[pid]
            }
            guard let ask else { return }
            let ms = Int(((ask.answeredAt ?? ask.at) - ask.at) * 1000)
            guard ask.toldWaiting || ms >= 250 else { return }
            let answer = error == .success || error == .noValue ? "answered" : "no answer (AX error \(error.rawValue))"
            Diagnostics.log("REFRONT", "pid=\(pid) \(answer) after \(ms)ms")
        }
    }

    /// Whether to ask the app once more to bring the window of the current switch forward.
    static func again(_ pid: pid_t, settling: Double = FocusRepairTestable.settling) -> FocusRepairTestable.Again {
        let now = CFAbsoluteTimeGetCurrent()
        // never asked, or so long ago that nothing says whether it answered
        guard let ask = withLock({ asks[pid] }), now - ask.at <= patience else { return .ask }
        let decision = FocusRepairTestable.again(sinceAnswer: ask.answeredAt.map { now - $0 }, appInFront: ParallelsKeyRouting.frontPid() == pid,
                                                 sinceAgain: ask.againAt.map { now - $0 },
                                                 spacing: Double(RuntimeFlags.zEnforceNativeReassertSpacingMs) / 1000, settling: settling)
        // most apps answer in a few ms: only a wait worth reading about
        if decision == .unanswered, !ask.toldWaiting, now - ask.at >= 0.1 {
            withLock { if asks[pid]?.id == ask.id { asks[pid]?.toldWaiting = true } }
            Diagnostics.log("REFRONT", "pid=\(pid) not asked again: no answer after \(Int((now - ask.at) * 1000))ms")
        }
        return decision
    }

    private static func withLock<T>(_ body: () -> T) -> T {
        lock.lock()
        defer { lock.unlock() }
        return body()
    }
}
