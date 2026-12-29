import Cocoa

/// The Mac windows of Parallels apps and their windows in Windows (`GuestWindowsTestable`). The helper finds a window by
/// its title and takes the front one that has it. With two notes of one title that was the other one: Parallels brought
/// it forward over the one asked for (2026-12-24), and from another Desktop. So where a title is shared, the window is
/// named by its HWND (`Winside.setForegroundAmongEqualTitles`). Main thread, except `Target`.
enum GuestWindows {
    struct Target {
        let wid: CGWindowID
        /// The windows of its app, most recently used first.
        let windows: [GuestWindowsTestable.MacWindow]
        let known: [CGWindowID: Int]
        /// Another Parallels window, of any app, has its title. The helper compares without case.
        let isTitleShared: Bool
        /// Taken for it at the first attempt, certain or not. The switch has changed the order in Windows since.
        var picked: Int?
        var isRetry = false
    }

    private static let defaultsKey = "guestWindows"
    /// Kept for the next launch: titles that are the same by then no longer tell the windows apart. A pair is only used
    /// while both sides still have the same title, so one from before a reboot does no harm.
    private static var known: [CGWindowID: Int] = (UserDefaults.standard.dictionary(forKey: defaultsKey) as? [String: Int] ?? [:])
        .reduce(into: [:]) { known, pair in CGWindowID(pair.key).map { known[$0] = pair.value } }
    private static var lastTarget: Target?
    private static var lastListedAt = CFAbsoluteTime(0)

    /// Ask before the switch changes the order of use. Also gives the Parallels windows their title of now, by which the
    /// helper is asked.
    static func target(_ window: Window) -> Target? {
        guard let wid = window.cgWindowId, window.application.isParallelsCoherence else { return nil }
        refreshTitles()
        let title = GuestWindowsTestable.comparable(window.title ?? "").lowercased()
        let isShared = windows().contains { $0 !== window && GuestWindowsTestable.comparable($0.title ?? "").lowercased() == title }
        // just after a restart, the other one may not be listed yet
        let mayBeShared = !Windows.didRestorePersistedFocusOrder && known[wid] != nil
        let target = Target(wid: wid, windows: macWindows(window.application.pid), known: known, isTitleShared: isShared || mayBeShared)
        lastTarget = target
        return target
    }

    /// For another attempt at the same switch.
    static func lastTarget(_ wid: CGWindowID?) -> Target? {
        guard var target = lastTarget, target.wid == wid else { return nil }
        target.isRetry = true
        return target
    }

    /// Whether the window in front in Windows can be this one, if the title says so. Only a certain pair says no: when
    /// a guess was wrong, the right one coming to the front must not be undone.
    static func canBe(_ wid: CGWindowID?, _ hwnd: Int) -> Bool {
        guard let wid, let target = lastTarget, target.wid == wid, target.isTitleShared, let own = known[wid] else { return true }
        return own == hwnd
    }

    static func picked(_ wid: CGWindowID, _ hwnd: Int) {
        guard lastTarget?.wid == wid else { return }
        lastTarget?.picked = hwnd
    }

    static func learn(_ pairs: [CGWindowID: Int], _ mac: [GuestWindowsTestable.MacWindow], _ guest: [GuestWindowsTestable.GuestWindow]) {
        // not by AltTab's list, which lacks windows for a while after a restart
        let existing = UnlistedWindows.descriptions(Array(known.keys)).map { Set($0.compactMap { $0[kCGWindowNumber] as? CGWindowID }) }
        let updated = GuestWindowsTestable.updated(known, pairs, mac, guest, existing: existing)
        guard updated != known else { return }
        known = updated
        UserDefaults.standard.set(Dictionary(uniqueKeysWithValues: updated.map { ("\($0.key)", $0.value) }), forKey: defaultsKey)
    }

    /// Pairs the app's windows while their titles still tell them apart, and puts right a pair that was wrong. A lone
    /// window too: a second one opens with its title. Once the switch is over: the helper does one thing at a time.
    static func learnLater(_ target: Target) {
        guard CFAbsoluteTimeGetCurrent() - lastListedAt > 10,
              let pid = Windows.list.first(where: { $0.cgWindowId == target.wid })?.application.pid else { return }
        lastListedAt = CFAbsoluteTimeGetCurrent()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
            Winside.listWindowsAsync { guest in
                refreshTitles()
                let mac = macWindows(pid), pairs = GuestWindowsTestable.pairs(mac, guest, known: known)
                learn(pairs, mac, guest)
                Diagnostics.log("WINSIDE", "guest windows of pid=\(pid): \(pairs.count) of \(mac.count) paired")
            }
        }
    }

    /// Parallels does not reliably say when a title changes, and only opening AltTab asks for them. One WindowServer call.
    private static func refreshTitles() {
        let windows = windows()
        let titles = (UnlistedWindows.descriptions(windows.map { $0.cgWindowId! }) ?? []).reduce(into: [CGWindowID: String]()) { titles, window in
            (window[kCGWindowNumber] as? CGWindowID).map { titles[$0] = window[kCGWindowName] as? String }
        }
        for window in windows {
            guard let title = titles[window.cgWindowId!],
                  GuestWindowsTestable.comparable(title) != GuestWindowsTestable.comparable(window.title ?? "") else { continue }
            window.refreshTitleIfChanged(title)
        }
    }

    private static func macWindows(_ pid: pid_t) -> [GuestWindowsTestable.MacWindow] {
        windows().filter { $0.application.pid == pid }.sorted { $0.lastFocusOrder < $1.lastFocusOrder }.map {
            GuestWindowsTestable.MacWindow(wid: $0.cgWindowId!, title: GuestWindowsTestable.comparable($0.title ?? ""),
                isPlacedByUse: $0.isPlacedByUse && Windows.didRestorePersistedFocusOrder)
        }
    }

    /// Those that Windows has as well: not Parallels' own "Starting..." panel.
    private static func windows() -> [Window] {
        Windows.list.filter { $0.cgWindowId != nil && $0.application.isParallelsCoherence && !$0.isParallelsHostPanel }
    }
}
