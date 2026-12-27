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
                  let actual = try? element.cgWindowId(), String(actual) == wid else { return nil }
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
                table[String(pid), default: [:]][String(wid)] = token as Data
            }
            guard table != written, let data = try? JSONEncoder().encode(table) else { return }
            try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            guard (try? data.write(to: file, options: .atomic)) != nil else { return }
            written = table
        }
    }
}
