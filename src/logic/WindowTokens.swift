import Cocoa

/// Finds the windows on other Spaces again after AltTab restarts. Accessibility only lists an app's windows on the
/// current Space, and `AXUIElement.windowsByBruteForce` stops at 1000 ids: an app that has run for weeks (e.g. a
/// terminal) has windows past that, which stayed unknown until their Space was visited. An element's token stays
/// valid as long as its window, so AltTab writes them down and tries them at the next launch.
/// A window's token is kept until AltTab has listed the window or WindowServer no longer has it: writing down only the
/// listed windows would lose, for good, those of an app that was slow to answer at launch.
enum WindowTokens {
    typealias Table = WindowTokensTestable.Table

    private struct Token {
        let data: Data
        var isAnswered = false
        var failures = 0
    }

    private static let file = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        .appendingPathComponent(Bundle.main.bundleIdentifier ?? "com.lwouis.alt-tab-macos").appendingPathComponent("window-tokens.json")
    /// From before the restart, by pid, by window id, until their window is listed.
    private static let unlisted: ConcurrentMap<String, [String: Token]> = {
        let saved = (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(Table.self, from: $0) } ?? [:]
        let map = ConcurrentMap<String, [String: Token]>()
        map.withLock { $0 = saved.mapValues { $0.mapValues { Token(data: $0) } } }
        return map
    }()
    private static let queue = DispatchQueue(label: "windowTokens", qos: .utility)
    private static let throttler = Throttler(delayInMs: 10_000)
    private static var written: Table?

    /// The app's windows known before the restart that still exist. Each is one AX call, made until the app answers it.
    static func windows(_ pid: pid_t) -> [AXUIElement] {
        let tokens = unanswered(pid)
        guard !tokens.isEmpty else { return [] }
        let timer = LightweightTimer()
        let wids = tokens.keys.sorted { tokens[$0]!.failures < tokens[$1]!.failures }
        let (found, answered) = WindowTokensTestable.ask(wids, isOutOfTime: { timer.hasElapsed(milliseconds: 500) }) { wid -> AXUIElement? in
            guard let element = _AXUIElementCreateWithRemoteToken(tokens[wid]!.data as CFData)?.takeRetainedValue(),
                  try "\(element.cgWindowId())" == wid else { return nil }
            return element
        }
        unlisted.withLock { map in
            answered.forEach { map["\(pid)"]?[$0]?.isAnswered = true }
            wids.filter { !answered.contains($0) }.forEach { map["\(pid)"]?[$0]?.failures += 1 }
        }
        Diagnostics.log("AXTOKENS", "pid=\(pid) saved=\(tokens.count) found=\(found.count) unanswered=\(tokens.count - answered.count) took=\(Int(timer.elapsedMilliseconds))ms")
        return found
    }

    /// For an app that did not answer for all of its tokens: asks again, with the delays of any AX call that fails.
    static func retryUnanswered(_ app: Application) {
        guard !unanswered(app.pid).isEmpty else { return }
        AXCallScheduler.shared.schedule(key: "tokens-\(app.pid)", context: app.debugId, pid: app.pid) { [weak app] in
            guard let app else { return }
            for window in windows(app.pid) {
                guard let wid = try? window.cgWindowId(), wid != 0 else { continue }
                Applications.updateWindowAttributes(window, wid, app)
            }
            guard unanswered(app.pid).isEmpty else { throw AxError.runtimeError }
        }
    }

    private static func unanswered(_ pid: pid_t) -> [String: Token] {
        unlisted.withLock { $0["\(pid)"]?.filter { !$0.value.isAnswered } ?? [:] }
    }

    /// Main thread. From here on, the window's token is in the file as long as the window is in the list.
    static func windowListed(_ window: Window) {
        guard let wid = window.cgWindowId else { return }
        unlisted.withLock { _ = $0["\(window.application.pid)"]?.removeValue(forKey: "\(wid)") }
        save()
    }

    /// Main thread. At most every 10 s, and only written when something changed.
    static func save() {
        throttler.throttleOrProceed {
            let windows = Windows.list.compactMap { window in
                window.cgWindowId.flatMap { wid in window.axUiElement.map { (window.application.pid, wid, $0) } }
            }
            let pending = unlisted.withLock { $0.mapValues { $0.mapValues(\.data) } }
            queue.async { write(windows, pending) }
        }
    }

    private static func write(_ windows: [(pid_t, CGWindowID, AXUIElement)], _ pending: Table) {
        var listed = Table()
        for (pid, wid, element) in windows {
            guard let token = _AXUIElementRemoteTokenCreate(element)?.takeRetainedValue() else { continue }
            listed["\(pid)", default: [:]]["\(wid)"] = token as Data
        }
        let owners = UnlistedWindows.descriptions(pending.values.flatMap { $0.keys.compactMap { CGWindowID($0) } }).map { windows in
            windows.reduce(into: [String: String]()) { owners, window in
                guard let wid = window[kCGWindowNumber] as? CGWindowID, let pid = window[kCGWindowOwnerPID] as? pid_t else { return }
                owners["\(wid)"] = "\(pid)"
            }
        }
        let table = WindowTokensTestable.toSave(listed: listed, unlisted: pending, owners: owners)
        guard table != written, let data = try? JSONEncoder().encode(table) else { return }
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard (try? data.write(to: file, options: .atomic)) != nil else { return }
        written = table
    }
}

/// The windows WindowServer has and AltTab does not list: they are on a Desktop not visited since AltTab started, and
/// no token leads to them. Their app is not one with no open window, which would be a tile on every Desktop.
enum UnlistedWindows {
    /// The apps with such a window on another Desktop. Main thread.
    private(set) static var pids = Set<pid_t>()
    private static let queue = DispatchQueue(label: "unlistedWindows", qos: .utility)
    private static let throttler = Throttler(delayInMs: 1000)

    /// Main thread. Also asks the apps with one on the Desktop you are on now for it, so a visit is enough: before,
    /// AltTab had to be opened there.
    static func review() {
        throttler.throttleOrProceed {
            let known = Set(Windows.list.compactMap(\.cgWindowId))
            let all = Spaces.idsAndIndexes.map { $0.0 }, visible = Spaces.visibleSpaces
            queue.async {
                // open ones: an app may keep a window it closed, and has none open then
                let here = Set(Spaces.windowsInSpaces(visible, false)), unlisted = Spaces.windowsInSpaces(all, false).filter { !known.contains($0) }
                let owners = owners(unlisted)
                DispatchQueue.main.async {
                    // One here that AltTab still leaves out after asking is no window you use.
                    pids = Set(owners.filter { !here.contains($0.key) }.values)
                    let near = Set(owners.filter { here.contains($0.key) }.values)
                    if !owners.isEmpty { Diagnostics.log("AXTOKENS", "not listed: \(owners.count) windows; apps with one here: \(near.count), elsewhere: \(pids.count)") }
                    Applications.list.filter { near.contains($0.pid) }.forEach(Applications.manuallyUpdateWindows)
                }
            }
        }
    }

    /// The app of each that could be a window you use: a normal level, not see-through, not tiny.
    private static func owners(_ ids: [CGWindowID]) -> [CGWindowID: pid_t] {
        (descriptions(ids) ?? []).reduce(into: [:]) { owners, window in
            guard window[kCGWindowLayer] as? Int == 0, window[kCGWindowAlpha] as? Double ?? 1 > 0,
                  let bounds = window[kCGWindowBounds] as? [String: Double], bounds["Width"] ?? 0 > 100, bounds["Height"] ?? 0 > 100,
                  let id = window[kCGWindowNumber] as? CGWindowID, let pid = window[kCGWindowOwnerPID] as? pid_t else { return }
            owners[id] = pid
        }
    }

    /// Those of them WindowServer still has; nil if it does not say.
    fileprivate static func descriptions(_ ids: [CGWindowID]) -> [[CFString: Any]]? {
        guard !ids.isEmpty else { return [] }
        var values = ids.map { UnsafeRawPointer(bitPattern: UInt($0)) }
        return values.withUnsafeMutableBufferPointer { CFArrayCreate(nil, $0.baseAddress, ids.count, nil) }
            .flatMap { CGWindowListCreateDescriptionFromArray($0) as? [[CFString: Any]] }
    }
}
