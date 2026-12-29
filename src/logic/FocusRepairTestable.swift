import Foundation

/// What AltTab may still do to a window it put in front once the user moves on (REL-120). A request to a busy app is
/// carried out seconds late, and one for a window on another Desktop takes the user back to that Desktop.
enum FocusRepairTestable {
    enum Hold: String {
        /// The Desktop is changing: both Desktops' windows are on screen, so the target is not the top one, and
        /// that is no reason to put it in front again.
        case sliding = "Desktop changing"
        /// The same, told by the window above the target being on a Desktop not shown: macOS did not say it slides.
        case passing = "another Desktop's window above"
        /// The target's Desktop was shown and no longer is.
        case left = "Desktop left"
    }

    /// Why the target is not put in front again now; nil: it may be. `shown` are the Desktops shown (one per display),
    /// `target` and `blocker` those of the target and of the window above it. A target whose Desktop has not been
    /// shown since the switch (`wasShown`) is where the user is going: never held.
    static func hold(wasShown: Bool, sliding: Bool, shown: Set<UInt64>, target: [UInt64], blocker: [UInt64] = []) -> Hold? {
        guard wasShown, !shown.isEmpty else { return nil }
        if !target.isEmpty && shown.isDisjoint(with: target) { return .left }
        if sliding { return .sliding }
        return !blocker.isEmpty && shown.isDisjoint(with: blocker) ? .passing : nil
    }

    enum Again: Equatable {
        case ask
        /// Asked again, or answered, moments ago.
        case tooSoon
        /// The app has not done the last request: another would only be one more to do late.
        case unanswered
    }

    /// How long after an app's answer the window list may not show yet what it did.
    static let settling = 0.1

    /// Whether to ask the target's app again to bring its window forward. `sinceAnswer`: how long ago it did the last
    /// request, nil if it has not. With another app in front, asking is what gets the target's back.
    static func again(sinceAnswer: Double?, appInFront: Bool, sinceAgain: Double?, spacing: Double, settling: Double = settling) -> Again {
        if let sinceAgain, sinceAgain < spacing { return .tooSoon }
        if !appInFront { return .ask }
        guard let sinceAnswer else { return .unanswered }
        return sinceAnswer < settling ? .tooSoon : .ask
    }

    /// How long after a switch a click or key press may still be the one that asked for it, seen late.
    static let askingInput = 0.05
    /// How long after a Desktop is shown an app may still get the front from macOS for that.
    static let landing = 0.3
    /// How long a switch may take to show the target's Desktop.
    static let longestSlide = 1.5

    /// Whether the user did something after the switch. What came before it asked for it, and says nothing of what
    /// comes to the front next (REL-122).
    static func follows(_ input: Double, _ switchedAt: Double) -> Bool {
        input - switchedAt > askingInput
    }

    /// Whether an app that takes the front now gets it from macOS: at the end of a slide the front goes to the app that
    /// last had it on that Desktop, whichever window was asked for. `crossed`: the target was on a Desktop not shown.
    /// `sinceArrival`: how long that Desktop has been shown, nil if it is not known to be yet.
    static func isLanding(crossed: Bool, sinceArrival: Double?, sinceSwitch: Double) -> Bool {
        guard crossed else { return false }
        return sinceArrival.map { $0 < landing } ?? (sinceSwitch < longestSlide)
    }

    /// Whether the app in front instead of the target's is there because of the switch, not because the user went to it:
    /// the app they came from (Parallels raises itself again), or the one macOS gave the front to on arrival.
    static func cameWithTheSwitch(front: Int32, target: Int32, source: Int32?, landed: Int32?, inputSince: Bool) -> Bool {
        front != target && !inputSince && (front == source || front == landed)
    }

    /// The suspects to raise now: only those on a Desktop shown. The others wait until theirs is.
    static func raisable(_ suspects: [(wid: UInt32, spaces: [UInt64])], sliding: Bool, shown: Set<UInt64>) -> [UInt32] {
        guard !sliding else { return [] }
        return suspects.filter { !shown.isDisjoint(with: $0.spaces) }.map { $0.wid }
    }

    /// Whether an app draws its pages with Chromium: a browser, one of its web apps, Electron or CEF. Only there does
    /// a window left with a stale key bit break anything (⌘C and the like; KeyWindowSuspects).
    static func usesChromium(bundleId: String?, frameworks: [String]) -> Bool {
        if let bundleId, chromiumBrowsers.contains(where: { bundleId == $0 || bundleId.hasPrefix($0 + ".") }) { return true }
        return frameworks.contains { $0.hasSuffix(" Framework.framework") }
    }

    private static let chromiumBrowsers = ["com.google.Chrome", "com.microsoft.edgemac", "com.brave.Browser", "com.vivaldi.Vivaldi",
                                           "com.operasoftware.Opera", "company.thebrowser.Browser", "org.chromium.Chromium"]
}
