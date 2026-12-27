import Cocoa

/// Finds the windows on other Spaces again after AltTab restarts. Accessibility only lists an app's windows on the
/// current Space, and `AXUIElement.windowsByBruteForce` stops at 1000 ids: an app that has run for weeks (e.g. a
/// terminal) has windows past that, which stayed unknown until their Space was visited. An element's token stays
/// valid as long as its window, so AltTab writes them down and tries them at the next launch.
enum WindowTokens {
    /// By pid, by window id. A pid used again by another app is harmless: a token only counts if it gives its window.
    typealias Table = [String: [String: Data]]

    private static let file = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        .appendingPathComponent(Bundle.main.bundleIdentifier ?? "com.lwouis.alt-tab-macos").appendingPathComponent("window-tokens.json")
    private static let atLaunch = (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(Table.self, from: $0) } ?? [:]
    private static let tried = ConcurrentMap<pid_t, Bool>()
    private static let queue = DispatchQueue(label: "windowTokens", qos: .utility)
    private static var lastSavedAt = CFAbsoluteTime(0)
    private static var written: Table?

    /// The app's windows known before the restart that still exist. Each is one AX call, so once per app.
    static func windows(_ pid: pid_t) -> [AXUIElement] {
        guard tried.withLock({ $0.updateValue(true, forKey: pid) }) == nil, let tokens = atLaunch[String(pid)] else { return [] }
        let timer = LightweightTimer()
        let found = tokens.compactMap { wid, token -> AXUIElement? in
            guard let element = _AXUIElementCreateWithRemoteToken(token as CFData)?.takeRetainedValue(),
                  let actual = try? element.cgWindowId(), "\(actual)" == wid else { return nil }
            return element
        }
        Diagnostics.log("AXTOKENS", "pid=\(pid) saved=\(tokens.count) found=\(found.count) took=\(Int(timer.elapsedMilliseconds))ms")
        return found
    }

    /// Main thread. At most every 10 s, and only written when something changed.
    static func save() {
        guard CFAbsoluteTimeGetCurrent() - lastSavedAt > 10 else { return }
        lastSavedAt = CFAbsoluteTimeGetCurrent()
        let windows = Windows.list.compactMap { window in
            window.cgWindowId.flatMap { wid in window.axUiElement.map { (window.application.pid, wid, $0) } }
        }
        queue.async {
            var table = Table()
            for (pid, wid, element) in windows {
                guard let token = _AXUIElementRemoteTokenCreate(element)?.takeRetainedValue() else { continue }
                table[String(pid), default: [:]]["\(wid)"] = token as Data
            }
            guard table != written, let data = try? JSONEncoder().encode(table) else { return }
            try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            guard (try? data.write(to: file, options: .atomic)) != nil else { return }
            written = table
        }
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
        var values = ids.map { UnsafeRawPointer(bitPattern: UInt($0)) }
        guard !ids.isEmpty, let array = values.withUnsafeMutableBufferPointer({ CFArrayCreate(nil, $0.baseAddress, ids.count, nil) }),
              let windows = CGWindowListCreateDescriptionFromArray(array) as? [[CFString: Any]] else { return [:] }
        return windows.reduce(into: [:]) { owners, window in
            guard window[kCGWindowLayer] as? Int == 0, window[kCGWindowAlpha] as? Double ?? 1 > 0,
                  let bounds = window[kCGWindowBounds] as? [String: Double], bounds["Width"] ?? 0 > 100, bounds["Height"] ?? 0 > 100,
                  let id = window[kCGWindowNumber] as? CGWindowID, let pid = window[kCGWindowOwnerPID] as? pid_t else { return }
            owners[id] = pid
        }
    }
}
