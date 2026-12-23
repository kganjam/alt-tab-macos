import Cocoa
import ShortcutRecorder

/// Keeps cycling while the next/previous-window shortcut stays down, at the pace of `HoldToCycleCurve`.
/// Carbon hotkeys (⌘⇥, ⌘`) fire once per press and never auto-repeat, so the repeat has to be ours.
/// Key-up events can be lost or reordered, and a repeat that trusted them kept cycling with only the hold
/// modifier down (REL-075). So a hold never relies on them: every step first reads the keys from the hardware,
/// and nothing may have been released since the press (`HoldToCycleTestable.holdIsUnbroken`). Releases only ever
/// end a hold early; a missing one cannot keep it running.
class HoldToCycle {
    static private(set) var isStepping = false
    private static var direction: HoldToCycleDirection?
    private static var downAt = CFTimeInterval(0)
    private static var dueAt = CFTimeInterval(0)
    private static var steps = 0
    private static var sawRelease = false
    private static var panelIsShown = false
    private static let timer = makeTimer()

    /// A next/previous-window shortcut just ran from a key press (not a system key repeat, which would restart
    /// a run that ended at the end of the list): the hold (re)starts, counted from the press
    static func shortcutTriggered(_ shortcut: ATShortcut, _ pressedAt: CFTimeInterval) {
        guard RuntimeFlags.holdToCycleEnabled, isCycleShortcut(shortcut) else { return }
        guard let live = liveDirection() else { stop("not held"); return }
        begin(live, pressedAt)
    }

    /// While a hold runs, it sets the pace: the system's own key repeats of these shortcuts are dropped
    static func ownsRepeat(of shortcut: ATShortcut) -> Bool {
        direction != nil && isCycleShortcut(shortcut)
    }

    /// A next-window hotkey went up. That alone ends nothing (the next step reads the keys), but the forward
    /// hold it belonged to is over: keys that are down again are a new press. A backward hold lives on ⇧
    static func hotkeyReleased() {
        if direction == .next { sawRelease = true }
    }

    /// The gallery came on screen. Nothing repeats before, and the press that opened it needs the gallery
    /// visible for half the minimum hold: the display delay (300ms with a Parallels window) can exceed that hold
    static func panelShown() {
        panelIsShown = true
        guard direction != nil, steps == 0 else { return }
        downAt = max(downAt, CACurrentMediaTime() - RuntimeFlags.holdToCycleCurve.minHoldMs / 2000)
        arm()
    }

    static func panelHidden() {
        panelIsShown = false
        stop("hide")
    }

    static func stop(_ reason: String) {
        guard direction != nil else { return }
        direction = nil
        timer.schedule(deadline: .distantFuture)
        Diagnostics.log("HOLDCYCLE", "stop reason=\(reason) steps=\(steps) held=\(Int(heldMs()))ms keyUpAgo=\(Int(msSince(.keyUp)))ms")
        if steps > 0 && App.appIsBeingUsed { Windows.preCaptureSelectedWindowForOverlay() }
    }

    private static func begin(_ newDirection: HoldToCycleDirection, _ pressedAt: CFTimeInterval = CACurrentMediaTime()) {
        direction = newDirection
        downAt = pressedAt
        steps = 0
        sawRelease = false
        arm()
    }

    private static func arm() {
        let delayMs = RuntimeFlags.holdToCycleCurve.msUntilNextStep(heldMs: heldMs())
        dueAt = CACurrentMediaTime() + delayMs / 1000
        schedule(delayMs)
    }

    private static func schedule(_ delayMs: Double) {
        timer.schedule(deadline: .now() + .microseconds(Int(max(delayMs, 0) * 1000)), leeway: .milliseconds(2))
    }

    /// One-shot, and re-armed only once its step has run: a stalled main thread delays steps, it never bursts them
    private static func tick() {
        guard let direction else { return }
        let lateMs = (CACurrentMediaTime() - dueAt) * 1000
        guard lateMs >= -2 else { schedule(-lateMs); return }
        guard !HoldToCycleTestable.needsSettling(lateMs: lateMs) else { settle(lateMs); return }
        guard RuntimeFlags.holdToCycleEnabled, let live = liveDirection() else { stop("released"); return }
        guard panelIsShown else { waitForPanel(); return }
        guard live == direction, holdIsUnbroken() else { begin(live); return }
        guard step(direction) else { stop("end of list"); return }
        steps += 1
        Diagnostics.log("HOLDCYCLE", "step=\(steps) direction=\(direction) held=\(Int(heldMs()))ms")
        arm()
    }

    private static func waitForPanel() {
        let waitMs = RuntimeFlags.holdToCycleCurve.minHoldMs
        dueAt = CACurrentMediaTime() + waitMs / 1000
        schedule(waitMs)
    }

    /// The main thread was stalled, so key events of that time may still be queued. They go first: a release
    /// marks the hold broken, a press restarts it. A hold that really lasted then goes on at its pace
    private static func settle(_ lateMs: Double) {
        Diagnostics.log("HOLDCYCLE", "late=\(Int(lateMs))ms held=\(Int(heldMs()))ms steps=\(steps): queued key events go first")
        dueAt = CACurrentMediaTime() + HoldToCycleTestable.settleMs / 1000
        schedule(HoldToCycleTestable.settleMs)
    }

    /// When it is broken, the keys that are down now start a new hold: nothing repeats until that one is long enough
    private static func holdIsUnbroken() -> Bool {
        let (held, sinceKeyUp, sinceModifierChange) = (heldMs(), msSince(.keyUp), msSince(.flagsChanged))
        let unbroken = HoldToCycleTestable.holdIsUnbroken(heldMs: held, sawRelease: sawRelease, msSinceKeyUp: sinceKeyUp, msSinceModifierChange: sinceModifierChange)
        if !unbroken { Diagnostics.log("HOLDCYCLE", "restart: hold not continuous held=\(Int(held))ms sawRelease=\(sawRelease) keyUpAgo=\(Int(sinceKeyUp))ms modifiersAgo=\(Int(sinceModifierChange))ms steps=\(steps)") }
        return unbroken
    }

    private static func msSince(_ eventType: CGEventType) -> Double {
        CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: eventType) * 1000
    }

    private static func step(_ direction: HoldToCycleDirection) -> Bool {
        let indexBefore = Windows.selectedWindowIndex
        isStepping = true
        App.cycleSelection(direction == .next ? .leading : .trailing)
        isStepping = false
        return Windows.selectedWindowIndex != indexBefore
    }

    private static func liveDirection() -> HoldToCycleDirection? {
        let modifiers = ModifierFlags.current
        guard App.appIsBeingUsed, KeyboardEventsTestable.activeHoldModifierIsDown(modifiers) else { return nil }
        let next = ControlsTab.shortcuts[Preferences.indexToName("nextWindowShortcut", App.shortcutIndex)]
        let previous = ControlsTab.shortcuts["previousWindowShortcut"]
        return HoldToCycleTestable.direction(holdIsDown: true, nextIsDown: isDown(next, modifiers), previousIsDown: isDown(previous, modifiers))
    }

    /// The shortcut's key is physically down, with the modifiers it adds to the hold shortcut's.
    /// A shortcut without a key (e.g. ⇧ for previous) is down when those added modifiers are.
    private static func isDown(_ atShortcut: ATShortcut?, _ modifiers: NSEvent.ModifierFlags) -> Bool {
        guard let shortcut = atShortcut?.shortcut else { return false }
        let ownModifiers = shortcut.carbonModifierFlags.cleaned() & ~holdModifiers()
        let ownModifiersAreDown = cocoaToCarbonFlags(modifiers).cleaned() & ownModifiers == ownModifiers
        guard shortcut.keyCode != .none else { return ownModifiers != 0 && ownModifiersAreDown }
        return ownModifiersAreDown && CGEventSource.keyState(.combinedSessionState, key: CGKeyCode(shortcut.carbonKeyCode))
    }

    private static func holdModifiers() -> CarbonModifierFlags {
        ControlsTab.shortcuts[Preferences.indexToName("holdShortcut", App.shortcutIndex)]?.shortcut.carbonModifierFlags.cleaned() ?? 0
    }

    private static func isCycleShortcut(_ shortcut: ATShortcut) -> Bool {
        shortcut.id.hasPrefix("nextWindowShortcut") || shortcut.id == "previousWindowShortcut"
    }

    private static func heldMs() -> Double {
        (CACurrentMediaTime() - downAt) * 1000
    }

    private static func makeTimer() -> DispatchSourceTimer {
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.setEventHandler { tick() }
        timer.schedule(deadline: .distantFuture)
        timer.resume()
        return timer
    }
}
