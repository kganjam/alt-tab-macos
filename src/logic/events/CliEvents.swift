class CliEvents {
    static let portName = "com.lwouis.alt-tab-macos.cli"

    static func observe() {
        var context = CFMessagePortContext(version: 0, info: nil, retain: nil, release: nil, copyDescription: nil)
        if let messagePort = CFMessagePortCreateLocal(nil, portName as CFString, handleEvent, &context, nil),
           let source = CFMessagePortCreateRunLoopSource(nil, messagePort, 0) {
            CFRunLoopAddSource(BackgroundWork.cliEventsThread.runLoop, source, .commonModes)
        } else {
            Logger.error { "Can't listen on message port. Is another AltTab already running?" }
            // TODO: should we quit or restart here?
            // It's complex since AltTab can be restarted sometimes,
            // and the new instance may coexist with the old for some duration
            // There is also the case of multiple instances at login
        }
    }

    private static let handleEvent: CFMessagePortCallBack = { (_: CFMessagePort?, _: Int32, _ data: CFData?, _: UnsafeMutableRawPointer?) in
        Logger.debug { "" }
        if let data,
           let message = String(data: data as Data, encoding: .utf8) {
            Logger.info { message }
            let output = CliServer.executeCommandAndSendReponse(message)
            if let responseData = try? CliServer.jsonEncoder.encode(output) as CFData {
                return Unmanaged.passRetained(responseData)
            }
        }
        Logger.error { "Failed to decode message" }
        return nil
    }
}

class CliServer {
    static let jsonEncoder = JSONEncoder()
    static let error = "error"
    static let noOutput = "noOutput"

    // main.sync is safe here: the main thread never synchronously waits on the CLI thread
    static func executeCommandAndSendReponse(_ rawValue: String) -> Codable {
        var output: Codable = ""
        DispatchQueue.main.sync {
            output = executeCommandAndSendReponse_(rawValue)
        }
        return output
    }

    private static func executeCommandAndSendReponse_(_ rawValue: String) -> Codable {
        if rawValue.hasPrefix("{") {
            return api(rawValue)
        }
        if rawValue == "--list" {
            return JsonWindowList(windows: Windows.list
                .filter { !$0.isWindowlessApp }
                .map { JsonWindow(id: $0.cgWindowId, title: $0.title) }
            )
        }
        if rawValue == "--detailed-list" {
            Windows.refreshSpacesOfWindows()
            return JsonWindowFullList(windows: Windows.list
                .filter { !$0.isWindowlessApp }
                .map { jsonWindowFull($0) }
            )
        }
        if rawValue == "--selection-state" {
            return selectionState()
        }
        if rawValue == "--hide" {
            App.hideUi(true)
            return noOutput
        }
        if rawValue == "--focus-target" {
            Diagnostics.startSwitchTiming("cli-focus-target")
            App.focusTarget()
            return noOutput
        }
        if rawValue.hasPrefix("--select="),
           let id = CGWindowID(rawValue.dropFirst("--select=".count)),
           let index = Windows.list.firstIndex(where: { $0.cgWindowId == id }) {
            Windows.updateSelectedAndHoveredWindowIndex(index)
            return noOutput
        }
        if rawValue.hasPrefix("--select-and-focus="),
           let id = CGWindowID(rawValue.dropFirst("--select-and-focus=".count)),
           let index = Windows.list.firstIndex(where: { $0.cgWindowId == id }) {
            Windows.updateSelectedAndHoveredWindowIndex(index)
            let selected = Windows.selectedWindow()
            Diagnostics.startSwitchTiming("cli-select-and-focus")
            App.focusSelectedWindow(selected)
            return selectionState(selected)
        }
        if rawValue.hasPrefix("--select-index="),
           let index = Int(rawValue.dropFirst("--select-index=".count)) {
            Windows.updateSelectedAndHoveredWindowIndex(index)
            return noOutput
        }
        if rawValue.hasPrefix("--focus="),
           let id = CGWindowID(rawValue.dropFirst("--focus=".count)) {
            focusWindow(id, "cli-focus")
            return noOutput
        }
        if rawValue.hasPrefix("--newest-wid=") {
            // Current highest on-screen wid of an app bundle (no focus). A scratch
            // helper reads this as a baseline BEFORE creating a window, then passes
            // it to --focus-newest=<bundle>:<wid>.
            let bundleId = String(rawValue.dropFirst("--newest-wid=".count))
            guard let pid = NSWorkspace.shared.runningApplications.first(where: { $0.bundleIdentifier == bundleId })?.processIdentifier else {
                return error
            }
            return JsonNewestWid(newestWindowId: Windows.currentNewestWindowId(forPid: pid))
        }
        if rawValue.hasPrefix("--focus-newest=") {
            // Focus the newest window of an app bundle, discovering it on-demand.
            // Lets a "open a new window" helper do: create window -> one CLI call,
            // with no polling — AltTab finds the just-created window itself and
            // reports the app that was frontmost (so the caller can restore it
            // when the new window closes).
            // Optional ":<minWid>" baseline (captured via --newest-wid BEFORE the
            // window is created) makes AltTab wait for a window strictly newer than
            // minWid, so a slow-to-register window (e.g. Finder, ~50ms) is fronted
            // the instant it appears, never a pre-existing one — no caller sleep.
            let arg = String(rawValue.dropFirst("--focus-newest=".count))
            let parts = arg.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
            let bundleId = String(parts[0])
            let minWid = parts.count > 1 ? (CGWindowID(String(parts[1])) ?? 0) : 0
            guard let pid = NSWorkspace.shared.runningApplications.first(where: { $0.bundleIdentifier == bundleId })?.processIdentifier,
                  let newWid = Windows.newestWindowId(forPid: pid, newerThan: minWid) else {
                return error
            }
            let prevBundle = NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? ""
            Diagnostics.startSwitchTiming("cli-focus-newest")
            App.hideUi(true)
            Windows.focusWindowByIdOnDemand(newWid)
            return JsonScratchFocus(newWindowId: newWid, previousFrontmostBundleId: prevBundle)
        }
        if rawValue.hasPrefix("--focusUsingLastFocusOrder="),
           let lastFocusOrder = Int(rawValue.dropFirst("--focusUsingLastFocusOrder=".count)), let window = (Windows.list.first { $0.lastFocusOrder == lastFocusOrder }) {
            Diagnostics.startSwitchTiming("cli-focus-last-order")
            App.hideUi(true)
            window.focus()
            return noOutput
        }
        if rawValue.hasPrefix("--dump-thumbnails=") {
            return dumpThumbnails(to: String(rawValue.dropFirst("--dump-thumbnails=".count)))
        }
        if rawValue == "--side-pane" {
            return TilesView.sidePane?.parts() ?? []
        }
        if rawValue.hasPrefix("--side-pane-press="),
           let index = Int(rawValue.dropFirst("--side-pane-press=".count)) {
            return App.appIsBeingUsed && TilesView.sidePane.press(index) ? noOutput : error
        }
        if rawValue.hasPrefix("--side-pane-rest="),
           let index = Int(rawValue.dropFirst("--side-pane-rest=".count)) {
            return App.appIsBeingUsed && TilesView.sidePane.rest(on: index < 0 ? nil : index) ? noOutput : error
        }
        if rawValue.hasPrefix("--side-pane-digit="),
           let digit = Int(rawValue.dropFirst("--side-pane-digit=".count)) {
            return App.appIsBeingUsed && TilesView.sidePane.pressDigit(digit) ? noOutput : error
        }
        if let output = runWindowCommand(rawValue) {
            return output
        }
        if rawValue.hasPrefix("--show="),
           let shortcutIndex = Int(rawValue.dropFirst("--show=".count)), (0..<Preferences.shortcutCount).contains(shortcutIndex) {
            App.showUi(shortcutIndex)
            return noOutput
        }
        return error
    }

    // MARK: - the API, docs/api.md

    private struct ApiReply: Codable {
        var ok = true
        var code: ApiRequest.Failure.Code?
        var error: String?
        var api: Int?
        var ops: [String]?
        var build: String?
        var windows: [JsonWindowFull]?
        /// The filter that lasts; left out when there is none.
        var filter: ApiFilter?
    }

    private static func api(_ json: String) -> ApiReply {
        do {
            return try api(ApiRequest.parse(json))
        } catch {
            let failure = error as? ApiRequest.Failure
            return ApiReply(ok: false, code: failure?.code ?? .badRequest, error: failure?.message ?? "\(error)")
        }
    }

    private static func api(_ request: ApiRequest) throws -> ApiReply {
        switch request {
        case .hello:
            return ApiReply(api: ApiRequest.version, ops: ApiRequest.ops, build: App.version)
        case .windows:
            Windows.refreshSpacesOfWindows()
            return ApiReply(windows: Windows.list.filter { !$0.isWindowlessApp }.map { jsonWindowFull($0) }, filter: WindowGroups.kept.map(ApiFilter.init))
        case .focus(let id):
            focusWindow(id, "api-focus")
        case .close(let id): try run("--close=", id)
        case .minimize(let id): try run("--minimize=", id)
        case .deminimize(let id): try run("--deminimize=", id)
        case .filter(let filter):
            // never hide windows where nothing on screen says so
            guard filter == nil || TilesView.showsFilter() else {
                throw ApiRequest.Failure(code: .refused, message: "a filter needs showTitlesPane and windowColorAttribute, and the Thumbnails style")
            }
            App.keepFilter(filter)
            return ApiReply(filter: WindowGroups.kept.map(ApiFilter.init))
        }
        return ApiReply()
    }

    private static func run(_ command: String, _ id: CGWindowID) throws {
        let output = runWindowCommand("\(command)\(id)") as? String
        guard output == noOutput else {
            let isKnown = Windows.list.contains { $0.cgWindowId == id }
            throw ApiRequest.Failure(code: isKnown ? .refused : .unknownWindow, message: isKnown ? "window \(id) cannot do that" : "no window \(id)")
        }
    }

    private static func focusWindow(_ id: CGWindowID, _ source: String) {
        Diagnostics.startSwitchTiming(source)
        App.hideUi(true)
        // Focuses immediately if known; otherwise discovers the window
        // on-demand (no wait for the throttled windowCreated scan), so a
        // just-created window passed straight from CGWindowList focuses fast.
        Windows.focusWindowByIdOnDemand(id)
    }

    /// `--close=<wid>`, `--minimize=<wid>`, `--deminimize=<wid>`: act on one window by id, like
    /// the switcher's close/minimize shortcuts. The AX action is queued, so `noOutput` means
    /// accepted; `error` means the id is unknown or the window can't take that action.
    static let windowCommands: [(prefix: String, canRun: (Window) -> Bool, run: (Window) -> Void)] = [
        ("--close=", { $0.canBeClosed() }, { App.closeWindow($0, reason: "cli-close") }),
        ("--minimize=", { $0.canBeMinDeminOrFullscreened() }, { App.setWindowMinimized($0, true, reason: "cli-minimize") }),
        ("--deminimize=", { $0.canBeMinDeminOrFullscreened() }, { App.setWindowMinimized($0, false, reason: "cli-deminimize") }),
    ]

    private static func runWindowCommand(_ rawValue: String) -> Codable? {
        guard let command = (windowCommands.first { rawValue.hasPrefix($0.prefix) }) else { return nil }
        guard let id = CGWindowID(rawValue.dropFirst(command.prefix.count)),
              let window = (Windows.list.first { $0.cgWindowId == id }),
              command.canRun(window) else { return error }
        command.run(window)
        return noOutput
    }

    /// Diagnostic: write every cached thumbnail as `<wid>.png` plus `index.json`
    /// (title/app/age) into `dir`, so the pixels AltTab would show can be inspected
    /// from a shell without Screen Recording. Snapshots on main; encodes off-main
    /// so the 2s CLI round-trip isn't blocked by PNG encoding.
    private static func dumpThumbnails(to dir: String) -> Codable {
        let now = CFAbsoluteTimeGetCurrent()
        let items: [(CGWindowID, CGImage, JsonWindowFull)] = Windows.list.compactMap { w in
            guard let wid = w.cgWindowId, case let .cgImage(img?)? = ThumbnailCache.shared.read(wid: wid) else { return nil }
            return (wid, img, jsonWindowFull(w, now))
        }
        BackgroundWork.screenshotsQueue.addOperation {
            let url = URL(fileURLWithPath: dir, isDirectory: true)
            try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
            for (wid, img, _) in items {
                autoreleasepool {
                    guard let dest = CGImageDestinationCreateWithURL(url.appendingPathComponent("\(wid).png") as CFURL, "public.png" as CFString, 1, nil) else { return }
                    CGImageDestinationAddImage(dest, img, nil)
                    CGImageDestinationFinalize(dest)
                }
            }
            try? jsonEncoder.encode(JsonWindowFullList(windows: items.map { $0.2 })).write(to: url.appendingPathComponent("index.json"))
        }
        return JsonThumbnailDump(directory: dir, thumbnails: items.count)
    }

    private static func selectionState(_ selectedWindow: Window? = Windows.selectedWindow()) -> JsonSelectionState {
        JsonSelectionState(
            appIsBeingUsed: App.appIsBeingUsed,
            selectedIndex: Windows.selectedWindowIndex,
            selectedWindow: selectedWindow.map { jsonWindowFull($0) },
            visibleThumbnailWindowIds: App.appIsBeingUsed ? TilesView.visibleWindowsForThumbnailRefresh().compactMap { $0.cgWindowId } : [],
            windows: Windows.list.filter { !$0.isWindowlessApp }.map { jsonWindowFull($0) })
    }

    private static func jsonWindowFull(_ window: Window, _ now: CFAbsoluteTime = CFAbsoluteTimeGetCurrent()) -> JsonWindowFull {
        let thumbnailAgeMs = window.thumbnailUpdatedAt > 0 ? (now - window.thumbnailUpdatedAt) * 1000 : nil
        return JsonWindowFull(
            id: window.cgWindowId,
            pid: window.application.pid,
            title: window.title,
            appName: window.application.localizedName,
            appBundleId: window.application.bundleIdentifier,
            spaceIndexes: window.spaceIndexes,
            lastFocusOrder: window.lastFocusOrder,
            creationOrder: window.creationOrder,
            isTabbed: window.isTabbed,
            isHidden: window.isHidden,
            isFullscreen: window.isFullscreen,
            isMinimized: window.isMinimized,
            isOnAllSpaces: window.isOnAllSpaces,
            isOnVisibleSpace: !Set(window.spaceIds).isDisjoint(with: Spaces.visibleSpaces),
            position: window.position,
            size: window.size,
            hasThumbnail: window.thumbnail != nil,
            thumbnailAgeMs: thumbnailAgeMs,
            thumbnailUpdateCount: window.thumbnailUpdateCount,
            shouldShowTheUser: window.shouldShowTheUser,
            displayHideReasons: Windows.displayHideReasons(window),
            isDisplayable: Windows.isDisplayableForCurrentUi(window)
        )
    }

    private struct JsonScratchFocus: Codable {
        var newWindowId: CGWindowID
        var previousFrontmostBundleId: String
    }

    private struct JsonNewestWid: Codable {
        var newestWindowId: CGWindowID
    }

    private struct JsonThumbnailDump: Codable {
        var directory: String
        var thumbnails: Int
    }

    private struct JsonWindowList: Codable {
        var windows: [JsonWindow]
    }

    private struct JsonWindow: Codable {
        var id: CGWindowID?
        var title: String
    }

    private struct JsonWindowFullList: Codable {
        var windows: [JsonWindowFull]
    }

    private struct JsonSelectionState: Codable {
        var appIsBeingUsed: Bool
        var selectedIndex: Int
        var selectedWindow: JsonWindowFull?
        var visibleThumbnailWindowIds: [CGWindowID]
        var windows: [JsonWindowFull]
    }

    private struct JsonWindowFull: Codable {
        var id: CGWindowID?
        var pid: pid_t
        var title: String
        // -- additional properties
        var appName: String?
        var appBundleId: String?
        var spaceIndexes: [SpaceIndex]
        var lastFocusOrder: Int
        var creationOrder: Int
        var isTabbed: Bool
        var isHidden: Bool
        var isFullscreen: Bool
        var isMinimized: Bool
        var isOnAllSpaces: Bool
        var isOnVisibleSpace: Bool
        var position: CGPoint?
        var size: CGSize?
        var hasThumbnail: Bool
        var thumbnailAgeMs: Double?
        var thumbnailUpdateCount: Int
        var shouldShowTheUser: Bool
        var displayHideReasons: [String]
        var isDisplayable: Bool
    }
}

class CliClient {
    // An argument missing from these lists launches a second AltTab instead of reaching the server
    private static let exactCommands: Set<String> = ["--list", "--detailed-list", "--selection-state", "--hide", "--focus-target", "--side-pane"]
    private static let prefixCommands = ["--select=", "--select-index=", "--select-and-focus=", "--focus=", "--focus-newest=", "--newest-wid=", "--focusUsingLastFocusOrder=", "--show=", "--dump-thumbnails=", "--side-pane-press=", "--side-pane-rest=", "--side-pane-digit="] + CliServer.windowCommands.map { $0.prefix }

    static func detectCommand() -> String? {
        let args = CommandLine.arguments
        guard args.count == 2, isKnownCommand(args[1]) else { return nil }
        return args[1]
    }

    private static func isKnownCommand(_ arg: String) -> Bool {
        exactCommands.contains(arg) || prefixCommands.contains { arg.hasPrefix($0) }
    }

    static func sendCommandAndProcessResponse(_ command: String) {
        do {
            let serverPortClient = try CFMessagePortCreateRemote(nil, CliEvents.portName as CFString).unwrapOrThrow()
            let data = try command.data(using: .utf8).unwrapOrThrow()
            var returnData: Unmanaged<CFData>?
            let _ = CFMessagePortSendRequest(serverPortClient, 0, data as CFData, 2, 2, CFRunLoopMode.defaultMode.rawValue, &returnData)
            let responseData = try returnData.unwrapOrThrow().takeRetainedValue()
            if let response = String(data: responseData as Data, encoding: .utf8) {
                if response != "\"\(CliServer.error)\"" {
                    if response != "\"\(CliServer.noOutput)\"" {
                        print(response)
                    }
                    exit(0)
                }
            }
            print("Couldn't execute command. Is it correct?")
            exit(1)
        } catch {
            print("AltTab.app needs to be running for CLI commands to work")
            exit(1)
        }
    }
}
