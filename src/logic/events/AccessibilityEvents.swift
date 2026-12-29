import Cocoa
import ApplicationServices.HIServices.AXUIElement
import ApplicationServices.HIServices.AXNotificationConstants

class AccessibilityEvents {
    // Coalesces the high-frequency window move/resize notification storm a live
    // drag/resize produces. Keyed per-element (CFHash, no IPC) so distinct
    // windows throttle independently; the interval is `axWindowGeometryThrottleMs`.
    // A rare CFHash collision between two simultaneously-dragged windows only
    // delays one window's intermediate update by up to the interval — never drops
    // the final state, since the trailing call re-reads live geometry.
    private static let windowGeometryEventThrottler = ThrottlerWithKey(delayInMs: RuntimeFlags.axWindowGeometryThrottleMs)

    static let axObserverCallback: AXObserverCallback = { _, element, notificationName, _ in
        let type = notificationName as String
        Logger.debug { type }
        // Throttle ONLY move/resize (the drag/resize storm). All other AX
        // notifications (focus/created/destroyed/miniaturized) are discrete and
        // low-frequency — they must not be delayed, so they bypass the throttle.
        // We keep queuing geometry events (leading edge runs now, a single
        // trailing edge runs the final state) but cap them to ~1/interval.
        if type == kAXWindowMovedNotification || type == kAXWindowResizedNotification {
            windowGeometryEventThrottler.throttleOrProceed(key: "\(type)-\(CFHash(element))") {
                submitHandleEvent(type, element)
            }
            return
        }
        submitHandleEvent(type, element)
    }

    private static func submitHandleEvent(_ type: String, _ element: AXUIElement) {
        AXCallScheduler.shared.submit {
            do { try handleEvent(type, element) }
            catch { Logger.debug { "handleEvent threw for \(type): stale element" } }
        }
    }

    private static func handleEvent(_ type: String, _ element: AXUIElement) throws {
        let pid = try element.pid()
        Logger.debug { "\(type) pid:\(pid)" }
        if isFocusedOrMainWindowChange(type) {
            guard RuntimeFlags.inAppFocusEventsEnabled else { return }
            AXCallScheduler.shared.schedule(key: focusChangeSchedulerKey(pid), context: "(pid:\(pid))", pid: pid) {
                try handleEventApp(type, pid, element)
            }
        } else if [kAXApplicationActivatedNotification, kAXApplicationHiddenNotification, kAXApplicationShownNotification].contains(type) {
            AXCallScheduler.shared.schedule(key: "pid-\(pid)", context: "(pid:\(pid))", pid: pid) {
                try handleEventApp(type, pid, element)
            }
        } else {
            let wid = (try? element.cgWindowId()) ?? 0
            if type == kAXWindowCreatedNotification && wid == 0 {
                AXCallScheduler.shared.schedule(key: "pid-\(pid)", context: "(pid:\(pid))", pid: pid) {
                    try handleEventApp(type, pid, element)
                }
                return
            }
            guard wid != 0 || type == kAXUIElementDestroyedNotification,
                  wid != TilesPanel.shared.windowNumber else { return }
            if type == kAXUIElementDestroyedNotification {
                DispatchQueue.main.async {
                    Logger.info { "\(type) wid:\(wid) pid:\(pid)" }
                    windowDestroyed(element, pid, wid)
                }
                return
            }
            AXCallScheduler.shared.schedule(key: "wid-\(wid)", context: "(pid:\(pid) wid:\(wid))", pid: pid) {
                try handleEventWindow(type, wid, pid, element)
            }
        }
    }

    private static func isFocusedOrMainWindowChange(_ type: String) -> Bool {
        type == kAXFocusedWindowChangedNotification || type == kAXMainWindowChangedNotification
    }

    /// In-app focus changes get their own scheduler key. "pid-<pid>" is shared with window-list
    /// refreshes (`Applications.manuallyUpdateWindows`) and the scheduler keeps only the latest
    /// pending block per key, so on a busy app a queued refresh would silently replace the focus
    /// change, and a focus change would replace a pending activation.
    static func focusChangeSchedulerKey(_ pid: pid_t) -> String {
        "pid-focus-\(pid)"
    }

    /// The window the app currently reports as focused (else main). Always read from the
    /// application element: kAXFocusedWindowChanged/kAXMainWindowChanged deliver the *window*
    /// that gained focus as the notification element (only kAXApplicationActivated delivers the
    /// application), and a window has no focused/main-window attribute. Reading those off the
    /// notification element returned nothing, which silently dropped every in-app focus change.
    private static func currentFocusedOrMainWindow(_ pid: pid_t, eventElement: AXUIElement) throws -> (focused: AXUIElement?, focusedWid: CGWindowID?, main: AXUIElement?, mainWid: CGWindowID?) {
        let attributes = try AXUIElementCreateApplication(pid).attributes([kAXFocusedWindowAttribute, kAXMainWindowAttribute])
        let focusedWid = try attributes.focusedWindow?.cgWindowId()
        let mainWid = try attributes.mainWindow?.cgWindowId()
        guard attributes.focusedWindow == nil, attributes.mainWindow == nil,
              let eventWid = try? eventElement.cgWindowId(), eventWid != 0 else {
            return (attributes.focusedWindow, focusedWid, attributes.mainWindow, mainWid)
        }
        return (eventElement, eventWid, nil, nil)
    }

    private static func handleEventApp(_ type: String, _ pid: pid_t, _ element: AXUIElement) throws {
        if type == kAXApplicationHiddenNotification || type == kAXApplicationShownNotification || type == kAXWindowCreatedNotification {
            DispatchQueue.main.async {
                Applications.appListUpdateThrottler.throttleOrProceed(key: "\(pid)") {
                    guard let app = Applications.findOrCreate(pid, false) else { return }
                    Logger.info { "\(type) app:\(app.debugId)" }
                    if type == kAXWindowCreatedNotification {
                        if !app.isParallelsCoherence {
                            Windows.releaseZOrderEnforcementForCreatedWindow(pid: pid, label: "app-created-window")
                        }
                        Applications.manuallyUpdateWindows(app)
                        if app.isParallelsCoherence {
                            Windows.requestZOrderTopReview(reason: "created-app-parallels", wid: 0)
                        } else {
                            Windows.requestZOrderReview(afterWindowLifecycleEvent: "created-app", wid: 0)
                        }
                        syncFrontmostAfterWindowCreationIfNeeded(app)
                    } else {
                        applicationHiddenOrShown(app, pid, type)
                    }
                }
            }
            return
        }
        let (appFocusedWindow, appFocusedWid, appMainWindow, appMainWid) = try currentFocusedOrMainWindow(pid, eventElement: element)
        KeyWindowSuspects.noteAppFocusedWindow(pid: pid, wid: appFocusedWid)
        if isFocusedOrMainWindowChange(type) {
            DispatchQueue.main.async {
                guard let app = Applications.findOrCreate(pid, false) else { return }
                Logger.info { "\(type) app:\(app.debugId)" }
                applicationFocusedOrMainWindowChanged(app, pid, type, appFocusedWindow, appFocusedWid, appMainWindow, appMainWid)
            }
            return
        }
        DispatchQueue.main.async {
            Applications.appListUpdateThrottler.throttleOrProceed(key: "\(pid)") {
                guard let app = Applications.findOrCreate(pid, false) else { return }
                Logger.info { "\(type) app:\(app.debugId)" }
                if type == kAXApplicationActivatedNotification {
                    applicationActivated(app, pid, type, appFocusedWindow, appFocusedWid)
                }
            }
        }
    }

    private static func applicationActivated(_ app: Application, _ pid: pid_t, _ type: String, _ appFocusedWindow: AXUIElement?, _ wid: CGWindowID?) {
        Diagnostics.log("AXEVENT", "applicationActivated pid=\(pid) app=\(app.bundleIdentifier ?? "?") guardActive=\(CFAbsoluteTimeGetCurrent() < Windows.altTabFocusTargetUntil) target=\(Windows.altTabFocusTarget?.debugId ?? "nil")")
        ParallelsKeyRouting.noteActivation(of: app)
        // it may come seconds late, with another app long in front
        if ParallelsKeyRouting.frontPid() == pid, Windows.releaseZOrderEnforcementForExternalForegroundOwner(wid: wid, pid: pid, label: type) {
            Windows.requestZOrderTopReview(reason: type, wid: wid ?? 0)
        }
        if App.shouldSuppressStaleAltTabTargetEvent(wid: wid, pid: pid, reason: type) { return }
        if Windows.shouldCounterPostAltTabParallelsActivation(for: app, wid: wid, reason: type) { return }
        if App.shouldSuppressPostAltTabFocusEvent(wid: wid, pid: pid, reason: type) { return }
        requestFocusEventZOrderReview(reason: "app-activated", wid: wid)
        diagnoseCrossProcessActivation(activatedApp: app, activatedPid: pid)
        if Windows.shouldSuppressApplicationActivation(for: app) { return }
        Applications.frontmostPid = pid
        if app.hasBeenActiveOnce != true {
            app.hasBeenActiveOnce = true
        }
        if let appFocusedWindow, let wid {
            // if there is a focusedWindow, we reuse existing code to process it as if it was a kAXFocusedWindowChangedNotification
            AXCallScheduler.shared.schedule(key: "wid-\(wid)", context: "\(type) \(app.debugId))", pid: pid) {
                try handleEventWindow(kAXFocusedWindowChangedNotification, wid, pid, appFocusedWindow)
            }
        } else {
            App.checkIfShortcutsShouldBeDisabled(nil, app)
            if let windowless = (Windows.list.first { $0.isWindowlessApp && $0.application.pid == pid }) {
                // same suppression as focusedWindowChanged: during an
                // AltTab-initiated Parallels transition, don't let a
                // coincidental windowless app activation promote its
                // window into position 0 on top of our target.
                if Windows.shouldSuppressFocusOrderUpdate(for: windowless) { return }
                if let windows = Windows.updateLastFocusOrder(windowless) {
                    App.refreshOpenUiAfterExternalEvent(windows)
                }
            }
        }
    }

    /// Owners of transient overlay windows whose pid disappears milliseconds
    /// after the click. Their activations look like misroutes but are just
    /// the underlying app re-foregrounding after the overlay dismisses.
    private static let transientClickOwners: Set<String> = ["Screenshot", "screencaptureui"]

    /// Detect Parallels Coherence cross-process divergence: AltTab targeted one
    /// Parallels Windows-app proxy pid, but a *different* Parallels proxy pid
    /// was activated. Symptom: window appears front but Parallels routes
    /// keys/clicks/repaints to the wrong Windows app — looks like a render hang.
    /// For Coherence→Coherence click-misroutes, actively restore the clicked
    /// window's pid to frontmost so the user's input lands on the right app.
    private static func diagnoseCrossProcessActivation(activatedApp: Application, activatedPid: pid_t) {
        guard activatedApp.isParallelsCoherence else { return }
        if let target = Windows.altTabFocusTarget,
           target.application.isParallelsCoherence,
           target.application.pid != activatedPid {
            Diagnostics.log("XPROC", "Parallels divergence: activated pid=\(activatedPid) (\(activatedApp.bundleIdentifier?.suffix(40) ?? "?")) but altTab target pid=\(target.application.pid) (\(target.debugId)) — input may route wrong")
        }
        let dt = CFAbsoluteTimeGetCurrent() - Windows.lastMouseClickTime
        guard dt < 1.0, Windows.lastMouseClickPid != 0, Windows.lastMouseClickPid != activatedPid else { return }
        guard !transientClickOwners.contains(Windows.lastMouseClickOwner) else { return }
        Diagnostics.log("XPROC", "click-misroute (+\(Int(dt*1000))ms): clicked wid=\(Windows.lastMouseClickWid) pid=\(Windows.lastMouseClickPid) (\(Windows.lastMouseClickOwner)) but activated pid=\(activatedPid) (\(activatedApp.bundleIdentifier?.suffix(40) ?? "?"))")
        guard let clickedWindow = Windows.list.first(where: { $0.cgWindowId == Windows.lastMouseClickWid }),
              clickedWindow.application.isParallelsCoherence else { return }
        // If the activated process opened a NEW window since the click, the
        // click legitimately spawned that window (e.g. opening a dialog out of
        // Windows Settings, which Parallels hosts in a different guest-proxy
        // pid) — this is not a misroute. Restoring focus to the clicked window
        // here would steal focus from, and bury, the brand-new window, making
        // it vanish within <1s. Only repair genuine render-hang misroutes,
        // where the activated app brings an EXISTING window forward.
        if Windows.pidCreatedWindowSince(activatedPid, since: Windows.lastMouseClickTime - 0.3) {
            Diagnostics.log("XPROC", "click-misroute repair suppressed: activated pid=\(activatedPid) opened a new window since the click (legitimate new window, not a misroute)")
            return
        }
        Windows.restoreFrontmostToTarget(targetWid: Windows.lastMouseClickWid, targetPid: Windows.lastMouseClickPid, frontPid: activatedPid, source: "XPROC", bypassThrottle: true)
    }

    private static func applicationFocusedOrMainWindowChanged(_ app: Application, _ pid: pid_t, _ type: String, _ appFocusedWindow: AXUIElement?, _ appFocusedWid: CGWindowID?, _ appMainWindow: AXUIElement?, _ appMainWid: CGWindowID?) {
        guard app.runningApplication.isActive else { return }
        let axWindow = appFocusedWindow ?? appMainWindow
        let wid = appFocusedWid ?? appMainWid
        Diagnostics.log("AXEVENT", "focusedOrMainWindowChanged type=\(type) pid=\(pid) app=\(app.bundleIdentifier ?? "?") wid=#\(wid ?? 0) guardActive=\(CFAbsoluteTimeGetCurrent() < Windows.altTabFocusTargetUntil)")
        if Windows.releaseZOrderEnforcementForExternalForegroundOwner(wid: wid, pid: pid, label: type) {
            Windows.requestZOrderTopReview(reason: type, wid: wid ?? 0)
        }
        if App.shouldSuppressStaleAltTabTargetEvent(wid: wid, pid: pid, reason: type) { return }
        if Windows.shouldCounterPostAltTabParallelsActivation(for: app, wid: wid, reason: type) { return }
        if App.shouldSuppressPostAltTabFocusEvent(wid: wid, pid: pid, reason: type) { return }
        Applications.frontmostPid = pid
        guard let axWindow, let wid else {
            app.focusedWindow = nil
            return
        }
        requestFocusEventZOrderReview(reason: type, wid: wid)
        AXCallScheduler.shared.schedule(key: "wid-\(wid)", context: "\(type) \(app.debugId))", pid: pid) {
            try handleEventWindow(kAXFocusedWindowChangedNotification, wid, pid, axWindow)
        }
    }

    private static func requestFocusEventZOrderReview(reason: String, wid: CGWindowID?) {
        let recentActiveAltTab = App.appIsBeingUsed || (!App.altTabFocusSourceInvalidated && CFAbsoluteTimeGetCurrent() - App.lastAltTabFocusAt < Double(RuntimeFlags.postAltTabFocusSuppressionMs) / 1000)
        if recentActiveAltTab {
            Windows.requestZOrderReview(reason: reason, wid: wid ?? 0, fullDelayMs: 500)
        } else {
            Windows.requestZOrderTopReview(reason: reason, wid: wid ?? 0)
        }
    }

    private static func applicationHiddenOrShown(_ app: Application, _ pid: pid_t, _ type: String) {
        app.isHidden = type == kAXApplicationHiddenNotification
        Windows.requestZOrderReview(reason: type, fullDelayMs: 500)
        let windows = Windows.list.filter {
            // for AXUIElement of apps, CFEqual or == don't work; looks like a Cocoa bug
            return $0.application.pid == pid
        }
        // if we process the "shown" event too fast, UI may not be ready; we add a delay to work around this
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(200)) {
            App.refreshOpenUiAfterExternalEvent(windows)
        }
    }

    static func handleEventWindow(_ type: String, _ wid: CGWindowID, _ pid: pid_t, _ element: AXUIElement) throws {
        let level = wid.level()
        // if we query .children on ourselves, AppKit calls layout directly from our thread instead of IPC; we avoid this
        let isSelf = pid == ProcessInfo.processInfo.processIdentifier
        let keys = [kAXTitleAttribute, kAXSubroleAttribute, kAXRoleAttribute, kAXSizeAttribute, kAXPositionAttribute, kAXFullscreenAttribute, kAXMinimizedAttribute] + (isSelf ? [] : [kAXChildrenAttribute])
        let a = try element.attributes(keys)
        let tabSiblingTitles = isSelf ? nil : TabGroup.extractTabTitles(a.children)
        DispatchQueue.main.async {
            Applications.windowListUpdateThrottler.throttleOrProceed(key: "\(wid)") {
                guard let app = Applications.findOrCreate(pid, false) else { return }
                Logger.info { "\(type) wid:\(wid) app:\(app.debugId)" }
                let findOrCreate = Windows.findOrCreate(element, wid, app, level, a.title, a.subrole, a.role, a.size, a.position, a.isFullscreen, a.isMinimized)
                guard let window = findOrCreate.0 else {
                    // we don't know this window, but it got focused, so let's update app.focusedWindow with nil
                    if type == kAXFocusedWindowChangedNotification && a.role != kAXSheetRole {
                        app.focusedWindow = nil
                    }
                    return
                }
                Logger.debug { "\(type) win:\(window.debugId)" }
                var tabStateChanged = false
                if tabSiblingTitles != nil || window.tabbedSiblingWids != nil {
                    tabStateChanged = TabGroup.updateState(window, tabSiblingTitles)
                }
                if findOrCreate.1 || (tabStateChanged && App.appIsBeingUsed) {
                    App.refreshOpenUiAfterExternalEvent([window])
                }
                if findOrCreate.1 {
                    Windows.noteWindowCreated(window, source: "ax-window-created")
                    Windows.releaseZOrderEnforcementForCreatedWindow(window)
                    Windows.requestZOrderReview(afterWindowLifecycleEvent: "created-window", wid: wid)
                    syncFrontmostAfterWindowCreationIfNeeded(app)
                }
                if type == kAXMainWindowChangedNotification || type == kAXFocusedWindowChangedNotification {
                    focusedWindowChanged(window)
                } else if type == kAXWindowResizedNotification || type == kAXWindowMovedNotification {
                    windowResizedOrMoved(window)
                } else if type == kAXWindowMiniaturizedNotification || type == kAXWindowDeminiaturizedNotification {
                    windowMiniaturizedOrDeminiaturized(window, type)
                } else if !findOrCreate.1 {
                    App.refreshOpenUiAfterExternalEvent([window])
                }
            }
        }
    }

    private static func syncFrontmostAfterWindowCreationIfNeeded(_ app: Application) {
        guard app.runningApplication.isActive else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(250)) {
            guard app.runningApplication.isActive else { return }
            _ = Windows.syncFocusOrderWithLiveFrontmostWindow()
        }
    }

    private static func windowDestroyed(_ windowAxUiElement: AXUIElement, _ pid: pid_t, _ wid: CGWindowID) {
        if let window = (Windows.list.first { $0.isEqualRobust(windowAxUiElement, wid) }) {
            let wasFrontmost = window.application.runningApplication.isActive
            let wasParallels = window.application.isParallelsCoherence
            let removedWid = window.cgWindowId ?? wid
            Diagnostics.log("AXEVENT", "windowDestroyed wid=\(wid) \(window.debugId ?? "?") wasFront=\(wasFrontmost) par=\(wasParallels)")
            Windows.removeWindows([window], true)
            Windows.requestZOrderReview(afterWindowLifecycleEvent: "destroyed", wid: removedWid)
            // When a Parallels window is closed while frontmost, macOS raises
            // the next window from the same process — which may not match our
            // recency order. Restore the correct z-order from our recency list.
            if wasFrontmost && wasParallels {
                Windows.restoreZOrderFromRecency()
            }
        }
    }

    private static func focusedWindowChanged(_ window: Window) {
        // photoshop will focus a window *after* you focus another app
        // we check that a focused window happens within an active app
        guard window.application.runningApplication.isActive else { return }
        if Windows.releaseZOrderEnforcementForExternalForegroundOwner(wid: window.cgWindowId, pid: window.application.pid, label: "focusedWindowChanged") {
            Windows.requestZOrderTopReview(reason: "focusedWindowChanged", wid: window.cgWindowId ?? 0)
        }
        if App.shouldSuppressStaleAltTabTargetEvent(wid: window.cgWindowId, pid: window.application.pid, reason: "focusedWindowChanged") { return }
        if App.shouldSuppressPostAltTabFocusEvent(wid: window.cgWindowId, pid: window.application.pid, reason: "focusedWindowChanged") { return }
        requestFocusEventZOrderReview(reason: "focused-window", wid: window.cgWindowId)
        // if the window is shown by alt-tab, we mark it as focused for this app
        // this avoids issues with dialogs, quicklook, etc (see scenarios from #1044 and #2003)
        window.application.focusedWindow = window
        App.checkIfShortcutsShouldBeDisabled(window, nil)
        // During an AltTab-initiated Parallels focus transition, Cocoa
        // often fires a brief spurious focus-changed for the target app's
        // PREVIOUSLY-key window before settling on the real target. Skip
        // `updateLastFocusOrder` for those so the recency list doesn't
        // get a stale window promoted to position 0.
        if Windows.shouldSuppressFocusOrderUpdate(for: window) { return }
        App.noteObservedFocusedWindow(window.cgWindowId)
        if let windows = Windows.updateLastFocusOrder(window) {
            App.refreshOpenUiAfterExternalEvent(windows)
            // Panel closed: refreshOpenUiAfterExternalEvent is a no-op, so pull a
            // fresh background capture of the just-focused window (and the one it
            // displaced) forward now instead of waiting out the periodic cadence.
            BackgroundThumbnailRefresher.shared.noteRecentlyActive(windows)
        }
    }

    private static func windowResizedOrMoved(_ window: Window) {
        if Windows.deferZOrderReviewIfDragging(wid: window.cgWindowId ?? 0) { return }
        window.updateSpacesAndScreen()
        Windows.requestWindowMovedResizedZOrderReview(wid: window.cgWindowId ?? 0)
        App.refreshOpenUiAfterExternalEvent([window])
    }

    private static func windowMiniaturizedOrDeminiaturized(_ window: Window, _ type: String) {
        if type == kAXWindowMiniaturizedNotification {
            window.isMinimized = true
            Windows.moveWindowToEndOfFocusOrder(window, reason: type)
        } else if type == kAXWindowDeminiaturizedNotification {
            window.isMinimized = false
            window.updateSpacesAndScreen()
            // Restored: its frozen thumbnail is now stale and it's capturable
            // again (no longer minimized) — pull a fresh capture forward now
            // instead of waiting out the tier cadence.
            BackgroundThumbnailRefresher.shared.noteRecentlyActive([window])
        }
        Windows.requestZOrderReview(reason: type, wid: window.cgWindowId ?? 0, invalidate: true, fullDelayMs: 500)
        App.refreshOpenUiAfterExternalEvent([window])
    }
}
