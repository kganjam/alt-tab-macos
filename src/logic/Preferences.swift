import Cocoa
import Carbon.HIToolbox.Events
import ShortcutRecorder

class Preferences {
    static var defaultValues: [String: Any] = {
        var values: [String: Any] = [
            "shortcutCount": "2",
            "nextWindowGesture": GesturePreference.disabled.indexAsString,
            "focusWindowShortcut": defaultShortcut(returnKeyEquivalent()),
            "previousWindowShortcut": defaultShortcut("⇧"),
            "cancelShortcut": defaultShortcut("⎋"),
            "lockSearchShortcut": defaultShortcut("Space"),
            "closeWindowShortcut": defaultShortcut("W"),
            "minDeminWindowShortcut": defaultShortcut("M"),
            "toggleFullscreenWindowShortcut": defaultShortcut("F"),
            "quitAppShortcut": defaultShortcut("Q"),
            "hideShowAppShortcut": defaultShortcut("H"),
            "searchShortcut": defaultShortcut("S"),
            "arrowKeysEnabled": "true",
            "vimKeysEnabled": "false",
            "mouseHoverEnabled": "false",
            "scrollPanelOnEdgeHover": "false",
            "cursorFollowFocus": CursorFollowFocus.never.indexAsString,
            "showTabsAsWindows": "false",
            "hideColoredCircles": "false",
            "windowDisplayDelay": "100",
            "coherenceDisplayDelay": "300",
            "parSameBoundaryDisplayDelayMs": "150",
            "appearanceStyle": AppearanceStylePreference.thumbnails.indexAsString,
            "appearanceSize": AppearanceSizePreference.auto.indexAsString,
            "appearanceTheme": AppearanceThemePreference.system.indexAsString,
            "theme": ThemePreference.macOs.indexAsString,
            "showOnScreen": ShowOnScreenPreference.active.indexAsString,
            "titleTruncation": TitleTruncationPreference.end.indexAsString,
            "alignThumbnails": AlignThumbnailsPreference.center.indexAsString,
            "showAppsOrWindows": ShowAppsOrWindowsPreference.windows.indexAsString,
            "showTitles": ShowTitlesPreference.windowTitle.indexAsString,
            "fadeOutAnimation": "false",
            "previewFadeInAnimation": "true",
            "startAtLogin": "true",
            "menubarIcon": MenubarIconPreference.outlined.indexAsString,
            "menubarIconShown": "true",
            "language": LanguagePreference.systemDefault.indexAsString,
            "exceptions": defaultExceptions(),
            "updatePolicy": UpdatePolicyPreference.autoCheck.indexAsString,
            "crashPolicy": CrashPolicyPreference.ask.indexAsString,
            "hideAppBadges": "false",
            "hideThumbnails": "false",
            "hideSpaceNumberLabels": "false",
            "hideStatusIcons": "false",
            "previewFocusedWindow": "false",
            "captureWindowsInBackground": "true",
            "thumbnailCaptureEnabled": "true",
            "thumbnailCaptureSettleGateEnabled": "true",
            "thumbnailUseScreenCaptureKit": "false",
            "visibleThumbnailRefreshIntervalMs": "4000",
            "thumbnailCaptureFocusSettleGateMs": "3000",
            "bgThumbnailRefreshEnabled": "true",
            "bgThumbnailHotTierSize": "10",
            "bgThumbnailHotIntervalMs": "60000",
            "bgThumbnailWarmIntervalMs": "300000",
            "bgThumbnailColdIntervalMs": "600000",
            "bgThumbnailHotJitterMs": "10000",
            "bgThumbnailWarmJitterMs": "30000",
            "bgThumbnailColdJitterMs": "60000",
            "bgThumbnailFirstRetryMs": "3000",
            "bgThumbnailIdleBackoffEnabled": "true",
            "bgThumbnailMaxBackoffMs": "600000",
            "bgThumbnailReconcileMs": "30000",
            "bgThumbnailDetachNonHotTier": "true",
            "bgThumbnailInitialMaxDelayMs": "250",
            "bgThumbnailTickIntervalMs": "500",
            "bgThumbnailMaxPerTick": "10",
            "bgThumbnailMaxConcurrent": "4",
            "bgThumbnailPostSelectionPauseMs": "3000",
            "bgThumbnailActivationSettleMs": "1500",
            "bgThumbnailContentChangeRefreshEnabled": "true",
            "bgThumbnailContentChangeMinIntervalMs": "15000",
            "bgThumbnailSessionSourceCaptureEnabled": "true",
            "bgThumbnailTransitionPauseMs": "6000",
            "bgThumbnailCaptureTimeoutQuarantineThreshold": "3",
            "bgThumbnailCaptureQuarantineMs": "300000",
            "bgThumbnailOverloadPauseEnabled": "true",
            "bgThumbnailOverloadExpiryThreshold": "5",
            "bgThumbnailCaptureLatencyOverloadMs": "2000",
            "bgThumbnailOverloadCooldownMs": "15000",
            "bgThumbnailOverloadProbeTimeoutMs": "25000",
            "bgThumbnailDisplayOffHoldEnabled": "true",
            "screenCaptureGuardEnabled": "true",
            "screenCaptureGuardConfirmMs": "1000",
            "screenCaptureGuardReleaseMs": "3000",
            "screenCaptureGuardSelectedMinIntervalMs": "2000",
            "screenCaptureGuardBurst": "32",
            "screenCaptureGuardPerSec": "4",
            "screenCaptureGuardMinAgeMs": "5000",
            "screenCaptureGuardSlowLatencyMs": "250",
            "screenCaptureGuardCatchUpMs": "30000",
            "screenCaptureGuardCatchUpPerTick": "2",
            "zOrderDegradedRecoveryEnabled": "true",
            "inAppFocusEventsEnabled": "true",
            "axCgWindowReconcileEnabled": "false",
            "bgThumbnailCoherenceEnabled": "true",
            "axWindowGeometryThrottleMs": "500",
            "focusOverlayCaptureEnabled": "true",
            "zOrderCacheEnabled": "true",
            "zOrderFixesEnabled": "true",
            "fastZOrderMonitorEnabled": "true",
            "fastZOrderNativeMonitorEnabled": "false",
            "fastZOrderMonitorIntervalMs": "25",
            "fastZOrderRepairFocusEnabled": "false",
            "fastZOrderRepairThrottleMs": "75",
            "fastZOrderSyntheticClickEnabled": "false",
            "parallelsTargetUserGeneratedFocusEnabled": "true",
            "parSameBoundaryTargetUserGeneratedFocusEnabled": "true",
            "parTargetAxFrontmostEnabled": "false",
            "parGuestPrefocusEnabled": "true",
            "parGuestForegroundDiagnosticsEnabled": "true",
            "parGuestForegroundReadinessEnabled": "true",
            "parGuestForegroundPollIntervalMs": "80",
            "parGuestForegroundStableMs": "60",
            "parGuestForegroundRetryIntervalMs": "140",
            "parGuestForegroundRetryMaxCount": "3",
            "skipCoherenceThumbnailsDuringPanel": "true",
            "parGuestPrefocusHostDelayMs": "20",
            "parGuestPrefocusMaxAgeMs": "220",
            "nativeNoWindowsFocusEnabled": "true",
            "nativeExperimentalFocusModesEnabled": "false",
            "zOrderEnforcementMs": "2500",
            "diagnosticsBasicPerfOnly": "false",
            "syncRefreshCoherenceTitlesBeforeShowing": "false",
            "coherenceTitleAxTimeoutMs": "60",
            "nativeFocusMode": "original",
            "nativeFocusClickFallbackEnabled": "false",
            "nativeFocusClickFallbackDelayMs": "60",
            "inputCaptureWatchdogMs": "15000",
            "inputCapturePassthroughMs": "3000",
            "showSelectedWindowTitle": "true",
            "showTitlesPane": "false",
            "titlesPaneWidth": "520",
            "titlesPaneOtherSpaces": "false",
            "windowColorAttribute": "",
            "holdToCycleEnabled": "true",
            "holdToCycleMinHoldMs": "250",
            "holdToCycleRampMs": "1000",
            "holdToCycleStartPerSec": "4",
            "holdToCycleMaxPerSec": "10",
            "parCrossBoundaryHideUiDelayMs": "200",
            "parSameBoundaryHideUiDelayMs": "30",
            "parHideMaxDelayMs": "1200",
            "parHidePollIntervalMs": "25",
            "parHideStableMs": "250",
            "parSameBoundaryHideStableMs": "250",
            "parSameBoundaryStackStableMs": "250",
            "parSameBoundaryStackStableWindowCount": "8",
            "parHideRequiresFrontmost": "true",
            "parTargetReassertDelayMs": "350",
            "parSameBoundaryReassertDelayMs": "120",
            "parTargetHardMaxDelayMs": "1600",
            "parTargetVisualReassertDelayMs": "450",
            "parTargetVisualReassertIntervalMs": "450",
            "parTargetVisualReassertMaxCount": "4",
            "parTargetAbsoluteMaxDelayMs": "600",
            "parToMacSyntheticClickEnabled": "true",
            "postAltTabFocusSuppressionMs": "2500",
            "protectNativeCommandBacktickShortcut": "false",
            "protectNativeCommandNumberShortcuts": "true",
            "screenRecordingPermissionSkipped": "false",
            "trackpadHapticFeedbackEnabled": "true",
            "settingsWindowShownOnFirstLaunch": "false",
            "winsideAutoRepairGuestConnectivity": "true",
        ]
        (0..<maxShortcutCount).forEach { index in
            values[indexToName("holdShortcut", index)] = defaultShortcut("⌥")
            values[indexToName("nextWindowShortcut", index)] = defaultShortcut(index == 0 ? "⇥" : (index == 1 ? keyAboveTabDependingOnInputSource() : ""))
        }
        (0...maxShortcutCount).forEach { index in
            values[indexToName("appsToShow", index)] = index == 1 ? AppsToShowPreference.active.indexAsString : (index == 2 ? AppsToShowPreference.nonActive.indexAsString : AppsToShowPreference.all.indexAsString)
            values[indexToName("spacesToShow", index)] = SpacesToShowPreference.all.indexAsString
            values[indexToName("screensToShow", index)] = ScreensToShowPreference.all.indexAsString
            values[indexToName("showMinimizedWindows", index)] = ShowHowPreference.showAtTheEnd.indexAsString
            values[indexToName("showHiddenWindows", index)] = ShowHowPreference.show.indexAsString
            values[indexToName("showFullscreenWindows", index)] = ShowHowPreference.show.indexAsString
            values[indexToName("showWindowlessApps", index)] = ShowHowPreference.showAtTheEnd.indexAsString
            values[indexToName("windowOrder", index)] = WindowOrderPreference.recentlyFocused.indexAsString
            values[indexToName("shortcutStyle", index)] = ShortcutStylePreference.focusOnRelease.indexAsString
        }
        return values
    }()

    // system preferences
    static var finderShowsQuitMenuItem: Bool { UserDefaults(suiteName: "com.apple.Finder")?.bool(forKey: "QuitMenuItem") ?? false }
    static let staticShortcutKeys = [
        "focusWindowShortcut", "previousWindowShortcut", "cancelShortcut", "lockSearchShortcut", "closeWindowShortcut",
        "minDeminWindowShortcut", "toggleFullscreenWindowShortcut", "quitAppShortcut", "hideShowAppShortcut", "searchShortcut",
    ]
    static var allShortcutPreferenceKeys: [String] {
        staticShortcutKeys + (0..<maxShortcutCount).flatMap { [indexToName("holdShortcut", $0), indexToName("nextWindowShortcut", $0)] }
    }
    static let emptyShortcut = Shortcut(code: .none, modifierFlags: [], characters: nil, charactersIgnoringModifiers: nil)
    private static let shortcutStorageStringField = "string"
    private static let shortcutStorageDataField = "secureData"

    // persisted values
    static var holdShortcut: [Shortcut?] { (0..<shortcutCount).map { CachedUserDefaults.shortcut(indexToName("holdShortcut", $0)) } }
    static var nextWindowShortcut: [Shortcut?] { (0..<shortcutCount).map { CachedUserDefaults.shortcut(indexToName("nextWindowShortcut", $0)) } }
    static var nextWindowGesture: GesturePreference { CachedUserDefaults.macroPref("nextWindowGesture", GesturePreference.allCases) }
    static var focusWindowShortcut: Shortcut? { CachedUserDefaults.shortcut("focusWindowShortcut") }
    static var previousWindowShortcut: Shortcut? { CachedUserDefaults.shortcut("previousWindowShortcut") }
    static var cancelShortcut: Shortcut? { CachedUserDefaults.shortcut("cancelShortcut") }
    static var lockSearchShortcut: Shortcut? { CachedUserDefaults.shortcut("lockSearchShortcut") }
    static var closeWindowShortcut: Shortcut? { CachedUserDefaults.shortcut("closeWindowShortcut") }
    static var minDeminWindowShortcut: Shortcut? { CachedUserDefaults.shortcut("minDeminWindowShortcut") }
    static var toggleFullscreenWindowShortcut: Shortcut? { CachedUserDefaults.shortcut("toggleFullscreenWindowShortcut") }
    static var quitAppShortcut: Shortcut? { CachedUserDefaults.shortcut("quitAppShortcut") }
    static var hideShowAppShortcut: Shortcut? { CachedUserDefaults.shortcut("hideShowAppShortcut") }
    static var searchShortcut: Shortcut? { CachedUserDefaults.shortcut("searchShortcut") }
    // periphery:ignore
    static var arrowKeysEnabled: Bool { CachedUserDefaults.bool("arrowKeysEnabled") }
    // periphery:ignore
    static var vimKeysEnabled: Bool { CachedUserDefaults.bool("vimKeysEnabled") }
    static var mouseHoverEnabled: Bool { CachedUserDefaults.bool("mouseHoverEnabled") }
    static var scrollPanelOnEdgeHover: Bool { CachedUserDefaults.bool("scrollPanelOnEdgeHover") }
    static var cursorFollowFocus: CursorFollowFocus { CachedUserDefaults.macroPref("cursorFollowFocus", CursorFollowFocus.allCases) }
    static var trackpadHapticFeedbackEnabled: Bool { CachedUserDefaults.bool("trackpadHapticFeedbackEnabled") }
    static var showTabsAsWindows: Bool { CachedUserDefaults.bool("showTabsAsWindows") }
    static var hideColoredCircles: Bool { CachedUserDefaults.bool("hideColoredCircles") }
    static var windowDisplayDelay: DispatchTimeInterval { DispatchTimeInterval.milliseconds(CachedUserDefaults.int("windowDisplayDelay")) }
    static var fadeOutAnimation: Bool { CachedUserDefaults.bool("fadeOutAnimation") }
    static var previewFadeInAnimation: Bool { CachedUserDefaults.bool("previewFadeInAnimation") }
    static var hideSpaceNumberLabels: Bool { CachedUserDefaults.bool("hideSpaceNumberLabels") }
    static var hideStatusIcons: Bool { CachedUserDefaults.bool("hideStatusIcons") }
    static var hideAppBadges: Bool { CachedUserDefaults.bool("hideAppBadges") }
    // periphery:ignore
    static var startAtLogin: Bool { CachedUserDefaults.bool("startAtLogin") }
    static var exceptions: [ExceptionEntry] { CachedUserDefaults.json("exceptions", [ExceptionEntry].self) }
    static var previewSelectedWindow: Bool { CachedUserDefaults.bool("previewFocusedWindow") }
    static var captureWindowsInBackground: Bool { CachedUserDefaults.bool("captureWindowsInBackground") }
    static var screenRecordingPermissionSkipped: Bool { CachedUserDefaults.bool("screenRecordingPermissionSkipped") }
    static var settingsWindowShownOnFirstLaunch: Bool { CachedUserDefaults.bool("settingsWindowShownOnFirstLaunch") }

    // macro values
    static var appearanceStyle: AppearanceStylePreference { CachedUserDefaults.macroPref("appearanceStyle", AppearanceStylePreference.allCases) }
    static var appearanceSize: AppearanceSizePreference { CachedUserDefaults.macroPref("appearanceSize", AppearanceSizePreference.allCases) }
    static var appearanceTheme: AppearanceThemePreference { CachedUserDefaults.macroPref("appearanceTheme", AppearanceThemePreference.allCases) }
    // periphery:ignore
    static var theme: ThemePreference { ThemePreference.macOs/*CachedUserDefaults.macroPref("theme", ThemePreference.allCases)*/ }
    static var showOnScreen: ShowOnScreenPreference { CachedUserDefaults.macroPref("showOnScreen", ShowOnScreenPreference.allCases) }
    static var titleTruncation: TitleTruncationPreference { CachedUserDefaults.macroPref("titleTruncation", TitleTruncationPreference.allCases) }
    static var alignThumbnails: AlignThumbnailsPreference { CachedUserDefaults.macroPref("alignThumbnails", AlignThumbnailsPreference.allCases) }
    static var showAppsOrWindows: ShowAppsOrWindowsPreference { CachedUserDefaults.macroPref("showAppsOrWindows", ShowAppsOrWindowsPreference.allCases) }
    static var showTitles: ShowTitlesPreference { CachedUserDefaults.macroPref("showTitles", ShowTitlesPreference.allCases) }
    static var updatePolicy: UpdatePolicyPreference { CachedUserDefaults.macroPref("updatePolicy", UpdatePolicyPreference.allCases) }
    static var crashPolicy: CrashPolicyPreference { CachedUserDefaults.macroPref("crashPolicy", CrashPolicyPreference.allCases) }
    static var appsToShow: [AppsToShowPreference] { (0...maxShortcutCount).map { CachedUserDefaults.macroPref(indexToName("appsToShow", $0), AppsToShowPreference.allCases) } }
    static var spacesToShow: [SpacesToShowPreference] { (0...maxShortcutCount).map { CachedUserDefaults.macroPref(indexToName("spacesToShow", $0), SpacesToShowPreference.allCases) } }
    static var screensToShow: [ScreensToShowPreference] { (0...maxShortcutCount).map { CachedUserDefaults.macroPref(indexToName("screensToShow", $0), ScreensToShowPreference.allCases) } }
    static var showMinimizedWindows: [ShowHowPreference] { (0...maxShortcutCount).map { CachedUserDefaults.macroPref(indexToName("showMinimizedWindows", $0), ShowHowPreference.allCases) } }
    static var showHiddenWindows: [ShowHowPreference] { (0...maxShortcutCount).map { CachedUserDefaults.macroPref(indexToName("showHiddenWindows", $0), ShowHowPreference.allCases) } }
    static var showFullscreenWindows: [ShowHowPreference] { (0...maxShortcutCount).map { CachedUserDefaults.macroPref(indexToName("showFullscreenWindows", $0), ShowHowPreference.allCases) } }
    static var showWindowlessApps: [ShowHowPreference] { (0...maxShortcutCount).map { CachedUserDefaults.macroPref(indexToName("showWindowlessApps", $0), ShowHowPreference.allCases) } }
    static var windowOrder: [WindowOrderPreference] { (0...maxShortcutCount).map { CachedUserDefaults.macroPref(indexToName("windowOrder", $0), WindowOrderPreference.allCases) } }
    static var shortcutStyle: ShortcutStylePreference { CachedUserDefaults.macroPref("shortcutStyle", ShortcutStylePreference.allCases) }
    static var menubarIcon: MenubarIconPreference { CachedUserDefaults.macroPref("menubarIcon", MenubarIconPreference.allCases) }
    static var menubarIconShown: Bool { CachedUserDefaults.bool("menubarIconShown") }
    static var language: LanguagePreference { CachedUserDefaults.macroPref("language", LanguagePreference.allCases) }

    static let minShortcutCount = 1
    static let maxShortcutCount = 9
    static var shortcutCount: Int {
        max(minShortcutCount, min(maxShortcutCount, CachedUserDefaults.int("shortcutCount")))
    }

    static let gestureIndex = maxShortcutCount

    static func initialize() {
        PreferencesMigrations.removeCorruptedPreferences()
        PreferencesMigrations.migratePreferences()
        registerDefaults()
    }

    static func resetAll() {
        UserDefaults.standard.removePersistentDomain(forName: App.bundleIdentifier)
    }

    static func registerDefaults() {
        UserDefaults.standard.register(defaults: defaultValues)
    }

    static func markSettingsWindowShownOnFirstLaunch() {
        set("settingsWindowShownOnFirstLaunch", "true", false)
    }

    static func defaultShortcut(_ keyEquivalent: String) -> [String: Any] {
        shortcutStorage(shortcutFromKeyEquivalent(keyEquivalent), keyEquivalent)
    }

    static func setShortcut(_ key: String, _ shortcut: Shortcut?, _ notify: Bool = true) {
        setShortcut(key, shortcut, stringRepresentation: nil, notify)
    }

    static func setShortcut(_ key: String, _ shortcut: Shortcut?, stringRepresentation: String?, _ notify: Bool = true) {
        UserDefaults.standard.set(shortcutStorage(shortcut, stringRepresentation), forKey: key)
        CachedUserDefaults.removeFromCache(key)
        if notify {
            PreferencesEvents.preferenceChanged(key)
        }
    }

    static func setShortcut(_ key: String, keyEquivalent: String, _ notify: Bool = true) {
        setShortcut(key, shortcutFromKeyEquivalent(keyEquivalent), stringRepresentation: keyEquivalent, notify)
    }

    static func shortcut(_ key: String) -> Shortcut? {
        CachedUserDefaults.shortcut(key)
    }

    static func set<T>(_ key: String, _ value: T, _ notify: Bool = true) where T: Encodable {
        UserDefaults.standard.set(key == "exceptions" ? jsonEncode(value) : value, forKey: key)
        CachedUserDefaults.removeFromCache(key)
        if notify {
            PreferencesEvents.preferenceChanged(key)
        }
    }

    static func remove(_ key: String, _ notify: Bool = true) {
        UserDefaults.standard.removeObject(forKey: key)
        CachedUserDefaults.removeFromCache(key)
        if notify {
            PreferencesEvents.preferenceChanged(key)
        }
    }

    static var all: [String: Any] { UserDefaults.standard.persistentDomain(forName: App.bundleIdentifier)! }

    static func onlyShowApplications() -> Bool {
        return Preferences.showAppsOrWindows == .applications && Preferences.appearanceStyle != .thumbnails
    }

    /// key-above-tab is ` on US keyboard, but can be different on other keyboards
    static func keyAboveTabDependingOnInputSource() -> String {
        return LiteralKeyCodeTransformer.shared.transformedValue(NSNumber(value: kVK_ANSI_Grave)) ?? "`"
    }

    static func returnKeyEquivalent() -> String {
        return LiteralKeyCodeTransformer.shared.transformedValue(NSNumber(value: kVK_Return)) ?? "↩"
    }

    static func defaultExceptions() -> String {
        return jsonEncode([
            ExceptionEntry(bundleIdentifier: "com.McAfee.McAfeeSafariHost", hide: .always, ignore: .none),
            ExceptionEntry(bundleIdentifier: "com.apple.finder", hide: .whenNoOpenWindow, ignore: .none),
        ] + [
            "com.microsoft.rdc.macos",
            "com.teamviewer.TeamViewer",
            "org.virtualbox.app.VirtualBoxVM",
            "com.parallels.",
            "com.citrix.XenAppViewer",
            "com.citrix.receiver.icaviewer.mac",
            "com.nicesoftware.dcvviewer",
            "com.vmware.fusion",
            "com.apple.ScreenSharing",
            "com.utmapp.UTM",
        ].map {
            ExceptionEntry(bundleIdentifier: $0, hide: .none, ignore: .whenFullscreen)
        })
    }

    static func jsonEncode<T>(_ value: T) -> String where T: Encodable {
        return String(data: try! JSONEncoder().encode(value), encoding: .utf8)!
    }

    static func archiveShortcut(_ shortcut: Shortcut?) -> Data {
        if #available(macOS 10.13, *) {
            return try! NSKeyedArchiver.archivedData(withRootObject: shortcut ?? emptyShortcut, requiringSecureCoding: true)
        }
        return NSKeyedArchiver.archivedData(withRootObject: shortcut ?? emptyShortcut)
    }

    static func shortcutStorage(_ shortcut: Shortcut?, _ stringRepresentation: String?) -> [String: Any] {
        [
            shortcutStorageStringField: stringRepresentation ?? shortcut?.readableStringRepresentation(isASCII: true) ?? "",
            shortcutStorageDataField: archiveShortcut(shortcut),
        ]
    }

    static func decodeShortcutStorage(_ value: Any) -> (Bool, Shortcut?) {
        guard let storage = value as? [String: Any], let data = storage[shortcutStorageDataField] as? Data else { return (false, nil) }
        return unarchiveShortcut(data)
    }

    static func unarchiveShortcut(_ data: Data) -> (Bool, Shortcut?) {
        let shortcut: Shortcut?
        if #available(macOS 10.13, *) {
            shortcut = try? NSKeyedUnarchiver.unarchivedObject(ofClass: Shortcut.self, from: data)
        } else {
            shortcut = NSKeyedUnarchiver.unarchiveObject(with: data) as? Shortcut
        }
        guard let shortcut else { return (false, nil) }
        return (true, shortcut.keyCode == .none && shortcut.modifierFlags == [] ? nil : shortcut)
    }

    static func shortcutFromKeyEquivalent(_ keyEquivalent: String) -> Shortcut? {
        keyEquivalent.isEmpty ? nil : Shortcut(keyEquivalent: keyEquivalent)
    }

    static func indexToName(_ baseName: String, _ index: Int) -> String {
        return baseName + (index == 0 ? "" : String(index + 1))
    }

    static func nameToIndex(_ name: String) -> Int {
        let digits = String(name.reversed().prefix { $0.isNumber }.reversed())
        guard !digits.isEmpty, let number = Int(digits) else { return 0 }
        return number - 1
    }
}

class CachedUserDefaults {
    static var cache = ConcurrentMap<String, Any>()

    static func removeFromCache(_ key: String) {
        cache.withLock { $0.removeValue(forKey: key) }
    }

    /// retrieve strings in the globalDomain (e.g. defaults read -g KeyRepeat)
    /// these may be nil since we they don't have default values from AltTab
    static func globalString(_ key: String) -> String? {
        if let cached = cache.withLock({ $0[key] }) {
            return cached as? String
        }
        if let string = UserDefaults.standard.string(forKey: key) {
            cache.withLock { $0[key] = string }
        }
        return nil
    }

    static func string(_ key: String) -> String {
        if let cachedFinalValue = cache.withLock({ $0[key] }) {
            return cachedFinalValue as! String
        }
        let finalValue = UserDefaults.standard.string(forKey: key)!
        cache.withLock { $0[key] = finalValue }
        return finalValue
    }

    static func shortcut(_ key: String) -> Shortcut? {
        if let cachedFinalValue = cache.withLock({ $0[key] }) {
            return cachedFinalValue as? Shortcut
        }
        guard let objectValue = UserDefaults.standard.object(forKey: key) else {
            cache.withLock { $0[key] = NSNull() }
            return nil
        }
        let (isValid, finalValue) = Preferences.decodeShortcutStorage(objectValue)
        if isValid {
            cache.withLock { $0[key] = finalValue ?? NSNull() }
            return finalValue
        }
        UserDefaults.standard.removeObject(forKey: key)
        return shortcut(key)
    }

    static func int(_ key: String) -> Int {
        return getThenConvertOrReset(key, { s in Int(s) })
    }

    static func bool(_ key: String) -> Bool {
        return getThenConvertOrReset(key, { s in Bool(s) })
    }

    static func double(_ key: String) -> Double {
        return getThenConvertOrReset(key, { s in Double(s) })
    }

    static func macroPref<A>(_ key: String, _ macroPreferences: [A]) -> A {
        return getThenConvertOrReset(key, { s in Int(s).flatMap { macroPreferences[safe: $0] } })
    }

    /// some UI elements (e.g. dropdown, radios) need an int. We find the right int from the MacroPreference index
    static func intFromMacroPref(_ key: String, _ macroPreferences: [MacroPreference]) -> Int {
        let macroPref = macroPref(key, macroPreferences)
        return macroPreferences.firstIndex { $0.localizedString == macroPref.localizedString }!
    }

    static func json<T>(_ key: String, _ type: T.Type) -> T where T: Decodable {
        return getThenConvertOrReset(key, { s in jsonDecode(s, type) })
    }

    private static func getThenConvertOrReset<T>(_ key: String, _ getterFn: (String) -> T?) -> T {
        if let cachedFinalValue = cache.withLock({ $0[key] }) {
            return cachedFinalValue as! T
        }
        let stringValue = UserDefaults.standard.string(forKey: key)!
        if let finalValue = getterFn(stringValue) {
            cache.withLock { $0[key] = finalValue }
            return finalValue
        }
        // value couldn't be read properly; we remove it and work with the default
        UserDefaults.standard.removeObject(forKey: key)
        let defaultStringValue = UserDefaults.standard.string(forKey: key)!
        let defaultFinalValue = getterFn(defaultStringValue)!
        cache.withLock { $0[key] = defaultFinalValue }
        return defaultFinalValue
    }

    private static func jsonDecode<T>(_ value: String, _ type: T.Type) -> T? where T: Decodable {
        return value.data(using: .utf8).flatMap { try? JSONDecoder().decode(type, from: $0) }
    }
}

enum RuntimeFlags {
    static var diagnosticsBasicPerfOnly: Bool { bool("diagnosticsBasicPerfOnly", default: false) }
    static var thumbnailCaptureEnabled: Bool { bool("thumbnailCaptureEnabled", default: true) }
    static var thumbnailCaptureSettleGateEnabled: Bool { bool("thumbnailCaptureSettleGateEnabled", default: true) }
    // Default OFF (reverted 2026-06-15): SCK routes captures through replayd as a
    // "screen-capture session" — each one toggles the global display-sharing /
    // recording-indicator state (a replayd + ControlCenter + NotificationCenter
    // storm at the capture rate) AND accumulates server-side in replayd/SkyLight
    // that our client-side autoreleasepool can't reclaim (replayd crashed in the
    // SCK screenshot path during the 2026-06-15 WindowServer 30GB watchdog hang).
    // The private CGSHWCaptureWindowList path sits below all that; with detach +
    // per-capture autoreleasepool + minimized-capture-once + 180s cadence its
    // IOSurface-tally footprint is a fraction of the build that originally aborted.
    // Flag kept for A/B; default to our own managed captures.
    static var thumbnailUseScreenCaptureKit: Bool { bool("thumbnailUseScreenCaptureKit", default: false) }
    // While the switcher is OPEN, re-capture visible thumbnails on this timer.
    // The on-show capture (and scroll-end/scroll-wheel) already refresh what
    // you're looking at, so this repeating timer only catches live content
    // changing under your gaze — it doesn't need 1.2s. At ~50 visible tiles a
    // 1.2s timer was ~40 captures/sec while open (the dominant in-panel CPU);
    // 4s cuts that ~3x with no practical staleness.
    static var visibleThumbnailRefreshIntervalMs: Int { int("visibleThumbnailRefreshIntervalMs", default: 4000) }
    static var thumbnailCaptureFocusSettleGateMs: Int { int("thumbnailCaptureFocusSettleGateMs", default: 3000) }
    static var focusOverlayCaptureEnabled: Bool { bool("focusOverlayCaptureEnabled", default: true) }
    static var zOrderCacheEnabled: Bool { bool("zOrderCacheEnabled", default: true) }
    static var zOrderFixesEnabled: Bool { bool("zOrderFixesEnabled", default: true) }
    // Phantom key window guard (KeyWindowSuspects): track AltTab targets the app never
    // confirmed as focused, and repair them with a real key/resign cycle.
    static var keyWindowSuspectTrackingEnabled: Bool { bool("keyWindowSuspectTrackingEnabled", default: true) }
    static var keyWindowSuspectRepairEnabled: Bool { bool("keyWindowSuspectRepairEnabled", default: true) }
    static var keyWindowSuspectRepairDelayMs: Int { int("keyWindowSuspectRepairDelayMs", default: 800) }
    static var keyWindowSuspectRaiseSettleMs: Int { int("keyWindowSuspectRaiseSettleMs", default: 40) }
    static var keyWindowSuspectRaiseTimeoutMs: Int { int("keyWindowSuspectRaiseTimeoutMs", default: 2000) }
    static var keyWindowSuspectMaxProbeMs: Int { int("keyWindowSuspectMaxProbeMs", default: 150) }
    // REL-114 (ParallelsKeyRouting): keep a Parallels helper's stuck "Starting…" launcher panel out
    // of the switcher, and enter a helper whose panel held its key window by re-activating it from
    // the target window (so Parallels routes keystrokes into the guest again).
    static var parallelsHostPanelHidingEnabled: Bool { bool("parallelsHostPanelHidingEnabled", default: true) }
    static var parallelsKeySafeActivationEnabled: Bool { bool("parallelsKeySafeActivationEnabled", default: true) }
    // How long the helper gets to activate itself from the focus click before AltTab SLPS-activates it.
    static var parallelsKeySafeSelfActivationWaitMs: Int { int("parallelsKeySafeSelfActivationWaitMs", default: 200) }
    // Drop queued AX re-asserts once a newer switch or a user click superseded them.
    static var staleAxReassertGuardEnabled: Bool { bool("staleAxReassertGuardEnabled", default: true) }
    /// An app that is in front because of the switch, not of the user, does not end it (REL-122).
    static var switchKeepsFrontEnabled: Bool { bool("switchKeepsFrontEnabled", default: true) }
    // Minimum spacing between ZENFORCE re-asserts for one native target (0 = every tick).
    static var zEnforceNativeReassertSpacingMs: Int { int("zEnforceNativeReassertSpacingMs", default: 200) }
    static var fastZOrderMonitorEnabled: Bool { bool("fastZOrderMonitorEnabled", default: true) }
    static var fastZOrderNativeMonitorEnabled: Bool { bool("fastZOrderNativeMonitorEnabled", default: false) }
    static var fastZOrderMonitorIntervalMs: Int { int("fastZOrderMonitorIntervalMs", default: 25) }
    static var fastZOrderRepairFocusEnabled: Bool { bool("fastZOrderRepairFocusEnabled", default: false) }
    static var fastZOrderRepairThrottleMs: Int { int("fastZOrderRepairThrottleMs", default: 75) }
    static var fastZOrderSyntheticClickEnabled: Bool { bool("fastZOrderSyntheticClickEnabled", default: false) }
    static var parallelsTargetUserGeneratedFocusEnabled: Bool { bool("parallelsTargetUserGeneratedFocusEnabled", default: true) }
    static var parSameBoundaryTargetUserGeneratedFocusEnabled: Bool { bool("parSameBoundaryTargetUserGeneratedFocusEnabled", default: true) }
    static var parTargetAxFrontmostEnabled: Bool { bool("parTargetAxFrontmostEnabled", default: false) }
    static var parGuestPrefocusEnabled: Bool { bool("parGuestPrefocusEnabled", default: true) }
    static var parGuestForegroundDiagnosticsEnabled: Bool { bool("parGuestForegroundDiagnosticsEnabled", default: true) }
    static var parGuestForegroundReadinessEnabled: Bool { bool("parGuestForegroundReadinessEnabled", default: true) }
    static var parGuestForegroundPollIntervalMs: Int { int("parGuestForegroundPollIntervalMs", default: 80) }
    static var parGuestForegroundStableMs: Int { int("parGuestForegroundStableMs", default: 60) }
    static var parGuestForegroundRetryIntervalMs: Int { int("parGuestForegroundRetryIntervalMs", default: 140) }
    static var parGuestForegroundRetryMaxCount: Int { int("parGuestForegroundRetryMaxCount", default: 3) }
    static var skipCoherenceThumbnailsDuringPanel: Bool { bool("skipCoherenceThumbnailsDuringPanel", default: true) }
    static var parGuestPrefocusHostDelayMs: Int { int("parGuestPrefocusHostDelayMs", default: 20) }
    static var parGuestPrefocusMaxAgeMs: Int { int("parGuestPrefocusMaxAgeMs", default: 220) }
    static var nativeNoWindowsFocusEnabled: Bool { bool("nativeNoWindowsFocusEnabled", default: true) }
    static var nativeExperimentalFocusModesEnabled: Bool { bool("nativeExperimentalFocusModesEnabled", default: false) }
    static var zOrderEnforcementMs: Int { int("zOrderEnforcementMs", default: 2500) }
    static var syncRefreshCoherenceTitlesBeforeShowing: Bool { bool("syncRefreshCoherenceTitlesBeforeShowing", default: false) }
    static var coherenceTitleAxTimeoutMs: Int { int("coherenceTitleAxTimeoutMs", default: 60) }
    static var nativeFocusClickFallbackEnabled: Bool { bool("nativeFocusClickFallbackEnabled", default: false) }
    static var nativeFocusClickFallbackDelayMs: Int { int("nativeFocusClickFallbackDelayMs", default: 60) }
    static var inputCaptureWatchdogMs: Int { int("inputCaptureWatchdogMs", default: 15000) }
    static var inputCapturePassthroughMs: Int { int("inputCapturePassthroughMs", default: 3000) }
    // The line above the tiles with the full title of the hovered or selected window (`TilesView.selectedTitle`).
    static var showSelectedWindowTitle: Bool { bool("showSelectedWindowTitle", default: true) }
    // The list of titles on the right of the tiles (`TitlesPane`), Thumbnails style only. Both apply at the next show.
    static var showTitlesPane: Bool { bool("showTitlesPane", default: false) }
    static var titlesPaneWidth: Int { int("titlesPaneWidth", default: 520) }
    // Under the titles, the most recently used windows on the Desktops not shown (`SidePane`); a click goes there.
    static var titlesPaneOtherSpaces: Bool { bool("titlesPaneOtherSpaces", default: false) }
    // Tiles and titles are outlined in the color `windowAttributesFiles` give for their value of this attribute
    // (e.g. project), and the titles pane shows the key above the titles; "" = none.
    static var windowColorAttribute: String { string("windowColorAttribute", default: "").trimmingCharacters(in: .whitespaces) }
    // Hold-to-cycle: keeping the next/previous-window shortcut down (⌘⇥, ⌘`, or with ⇧ to go backwards)
    // keeps cycling. Nothing repeats until the key has been down `holdToCycleMinHoldMs`; the pace then climbs
    // from `holdToCycleStartPerSec` to `holdToCycleMaxPerSec` windows per second over `holdToCycleRampMs`.
    // Read at every step, so a `defaults write` applies to the next hold without a restart.
    static var holdToCycleEnabled: Bool { bool("holdToCycleEnabled", default: true) }
    static var holdToCycleCurve: HoldToCycleCurve {
        HoldToCycleCurve(minHoldMs: int("holdToCycleMinHoldMs", default: 250), rampMs: int("holdToCycleRampMs", default: 1000),
            startPerSec: double("holdToCycleStartPerSec", default: 4), maxPerSec: double("holdToCycleMaxPerSec", default: 10))
    }
    static var parCrossBoundaryHideUiDelayMs: Int { int("parCrossBoundaryHideUiDelayMs", default: 200) }
    static var parSameBoundaryHideUiDelayMs: Int { int("parSameBoundaryHideUiDelayMs", default: 30) }
    static var parHideMaxDelayMs: Int { int("parHideMaxDelayMs", default: 1200) }
    static var parHidePollIntervalMs: Int { int("parHidePollIntervalMs", default: 25) }
    static var parHideStableMs: Int { int("parHideStableMs", default: 250) }
    static var parSameBoundaryDisplayDelayMs: Int { int("parSameBoundaryDisplayDelayMs", default: 150) }
    static var parSameBoundaryHideStableMs: Int { int("parSameBoundaryHideStableMs", default: 250) }
    static var parSameBoundaryStackStableMs: Int { int("parSameBoundaryStackStableMs", default: 250) }
    static var parSameBoundaryStackStableWindowCount: Int { int("parSameBoundaryStackStableWindowCount", default: 8) }
    static var parHideRequiresFrontmost: Bool { bool("parHideRequiresFrontmost", default: true) }
    static var parTargetReassertDelayMs: Int { int("parTargetReassertDelayMs", default: 350) }
    static var parSameBoundaryReassertDelayMs: Int { int("parSameBoundaryReassertDelayMs", default: 120) }
    static var parTargetHardMaxDelayMs: Int { int("parTargetHardMaxDelayMs", default: 1600) }
    static var parTargetVisualReassertDelayMs: Int { int("parTargetVisualReassertDelayMs", default: 450) }
    static var parTargetVisualReassertIntervalMs: Int { int("parTargetVisualReassertIntervalMs", default: 450) }
    static var parTargetVisualReassertMaxCount: Int { int("parTargetVisualReassertMaxCount", default: 4) }
    static var parTargetAbsoluteMaxDelayMs: Int { int("parTargetAbsoluteMaxDelayMs", default: 600) }
    /// When host-side parHide evidence (target at z0, frontmost, stable) has
    /// held for at least this many ms past the required stable threshold,
    /// drop the guest.ready requirement and fire parHideNow. Mitigates the
    /// case where guest title-matching fails (e.g., Outlook reports
    /// inbox-specific titles) and every Coherence switch eats the full
    /// `parTargetAbsoluteMaxDelayMs` (~1.8s) timeout.
    static var parGuestBypassHostStableMs: Int { int("parGuestBypassHostStableMs", default: 0) }
    /// Post a synthetic SkyLight click on the target Mac window when
    /// switching from Parallels Coherence to a native macOS window. SLPS
    /// alone makes the target frontmost but doesn't always trigger full
    /// NSApp activation — without the click, traffic-light buttons stay
    /// grey and the user perceives the app as inactive. Browsers
    /// (Chrome/Safari/Edge/Firefox/etc.) are in
    /// `parToMacSyntheticClickUnsafeBundlePrefixes` and skip the click
    /// because synthetic clicks can accidentally activate links/buttons.
    static var parToMacSyntheticClickEnabled: Bool { bool("parToMacSyntheticClickEnabled", default: true) }
    static var postAltTabFocusSuppressionMs: Int { int("postAltTabFocusSuppressionMs", default: 2500) }
    static var protectNativeCommandBacktickShortcut: Bool { bool("protectNativeCommandBacktickShortcut", default: false) }
    static var protectNativeCommandNumberShortcuts: Bool { bool("protectNativeCommandNumberShortcuts", default: true) }
    // When the winside helper is reachable-but-blocked (it IS listening in the
    // guest, but the host can't connect — guest Windows Firewall dropping inbound
    // because the Parallels network reclassified to the Public profile), AltTab's
    // normal kill+relaunch self-heal is futile (it keeps killing a working
    // listener). With this on, AltTab instead repairs the guest via an elevated
    // `prlctl exec` (runs as the guest SYSTEM account — no UAC): allow inbound TCP
    // 18765 on all profiles + reapply the firewall policy + set the network back to
    // Private. Off → AltTab only logs the diagnosis and the manual fix.
    static var winsideAutoRepairGuestConnectivity: Bool { bool("winsideAutoRepairGuestConnectivity", default: true) }
    static var bgThumbnailRefreshEnabled: Bool { bool("bgThumbnailRefreshEnabled", default: true) }
    static var bgThumbnailHotTierSize: Int { int("bgThumbnailHotTierSize", default: 10) }
    // The periodic background cadence is deliberately slow: the freshness that
    // matters is driven by events, not polling. Every window gets a thumbnail
    // once on discovery (register), the in-panel timer refreshes whatever's
    // visible on show, and a window is pulled forward to a fresh capture the
    // moment it comes to the foreground (noteRecentlyActive). So the periodic
    // refresh only exists to catch silent background content changes, which
    // don't need a fast cadence — hence 60s hot / 5min warm / 10min cold. This
    // is the main lever for AltTab's idle CPU (was 5s hot ≈ 2 captures/sec).
    static var bgThumbnailHotIntervalMs: Int { int("bgThumbnailHotIntervalMs", default: 60000) }
    static var bgThumbnailWarmIntervalMs: Int { int("bgThumbnailWarmIntervalMs", default: 300000) }
    static var bgThumbnailColdIntervalMs: Int { int("bgThumbnailColdIntervalMs", default: 600000) }
    static var bgThumbnailHotJitterMs: Int { int("bgThumbnailHotJitterMs", default: 10000) }
    static var bgThumbnailWarmJitterMs: Int { int("bgThumbnailWarmJitterMs", default: 30000) }
    static var bgThumbnailColdJitterMs: Int { int("bgThumbnailColdJitterMs", default: 60000) }
    // A shown window (hot/warm) that has NO thumbnail yet — e.g. its first
    // capture failed — is retried at this short cadence (not the long tier
    // interval) until it has at least one image. Guarantees every visible
    // window always has a thumbnail without making the steady-state cadence fast.
    static var bgThumbnailFirstRetryMs: Int { int("bgThumbnailFirstRetryMs", default: 3000) }
    // Idle backoff: a window whose captured content is byte-identical to its
    // previous capture is static, so its periodic-refresh interval is doubled per
    // consecutive unchanged capture, up to `bgThumbnailMaxBackoffMs`. Reset to the
    // tier's base cadence the moment the window changes or is activated
    // (noteRecentlyActive). This is the second idle-CPU lever after the slow base
    // cadence: a static hot window drops from 60s toward the 10-min ceiling. The
    // cap is only effective for tiers whose base is below it (hot 60s, warm 5min);
    // cold (10min base) is already at the ceiling.
    static var bgThumbnailIdleBackoffEnabled: Bool { bool("bgThumbnailIdleBackoffEnabled", default: true) }
    static var bgThumbnailMaxBackoffMs: Int { int("bgThumbnailMaxBackoffMs", default: 600000) }
    /// How often the background refresher reconciles its window list against
    /// the live WindowServer window list (zombie GC), releasing thumbnails
    /// (and their IOSurfaces) for windows that closed without an AX-destroyed
    /// event. Previously this only ran on panel-show.
    static var bgThumbnailReconcileMs: Int { int("bgThumbnailReconcileMs", default: 30000) }
    /// Default ON: only the hot tier (top-N recently-focused) keeps live IOSurface-backed
    /// thumbnails; warm/cold background captures are detached into malloc bitmaps so their
    /// WindowServer capture IOSurface is released immediately. Bounding live surfaces to
    /// ~hotTierSize was the only thing that actually held: the "lifecycle bounding is enough"
    /// hypothesis was falsified — with detach off, live surfaces track the *window* count
    /// (~160 on a busy multi-monitor session, ~16x hotTierSize) and WindowServer still aborted
    /// via WSIOSurfaceDebugTallyAndAbort. Watch `liveSurfaces=` (NOT `surfaces=`, which counts
    /// detached malloc copies too) in the THUMBCACHE log; with this on it stays ~hotTierSize.
    /// Trade-off: warm/cold thumbnails fault+re-upload from compressed malloc on first paint
    /// after idle (slightly slower cold) instead of staying GPU-resident.
    static var bgThumbnailDetachNonHotTier: Bool { bool("bgThumbnailDetachNonHotTier", default: true) }
    // Near-immediate first capture: a newly discovered window gets its first
    // thumbnail within ~this delay + one tick, so every window has at least one
    // image ASAP. Kept small (not 0) only to spread a startup discovery burst;
    // the tick's maxPerTick/maxConcurrent gate bounds it regardless.
    static var bgThumbnailInitialMaxDelayMs: Int { int("bgThumbnailInitialMaxDelayMs", default: 250) }
    static var bgThumbnailTickIntervalMs: Int { int("bgThumbnailTickIntervalMs", default: 500) }
    static var bgThumbnailMaxPerTick: Int { int("bgThumbnailMaxPerTick", default: 10) }
    static var bgThumbnailMaxConcurrent: Int { int("bgThumbnailMaxConcurrent", default: 4) }
    static var bgThumbnailPostSelectionPauseMs: Int { int("bgThumbnailPostSelectionPauseMs", default: 3000) }
    // Event-driven freshness (no polling; every capture still passes the tick's
    // budget/breaker/quarantine gates). Apps like Edge/Chromium stop painting
    // hidden windows, so re-capturing them on a timer can't return fresher pixels
    // — freshness comes from capturing at the right moments instead:
    // - activation: the newly focused window is captured this long after focus,
    //   once it has repainted (also the min spacing for a session-source capture);
    // - content change: a title change/resize schedules one settled capture, at
    //   most once per `bgThumbnailContentChangeMinIntervalMs` per window, and is
    //   ignored once such a capture proves the window isn't repainting (frozen);
    // - session source: the window an AltTab session leaves is captured at session
    //   start, while still frontmost and fresh (one capture per session).
    static var bgThumbnailActivationSettleMs: Int { int("bgThumbnailActivationSettleMs", default: 1500) }
    static var bgThumbnailContentChangeRefreshEnabled: Bool { bool("bgThumbnailContentChangeRefreshEnabled", default: true) }
    static var bgThumbnailContentChangeMinIntervalMs: Int { int("bgThumbnailContentChangeMinIntervalMs", default: 15000) }
    static var bgThumbnailSessionSourceCaptureEnabled: Bool { bool("bgThumbnailSessionSourceCaptureEnabled", default: true) }
    // Pause ALL thumbnail captures for this long after a display reconfiguration,
    // power-source (AC<->battery) change, or wake — WindowServer recomposites
    // every window then, and piling CGSHWCaptureWindowList work on top is the
    // observed trigger for the unresponsive-WindowServer freeze on AC plug/unplug
    // + external-display connect.
    static var bgThumbnailTransitionPauseMs: Int { int("bgThumbnailTransitionPauseMs", default: 6000) }
    // After this many consecutive capture timeouts (dispatched but no completion
    // within the in-flight watchdog), a window is quarantined: its background
    // capture is suspended for `bgThumbnailCaptureQuarantineMs` instead of being
    // re-dispatched every tick. An un-capturable window (offscreen/Coherence/dead
    // surface) whose capture never completes was the retry-storm that hung and
    // watchdog-killed WindowServer (2026-07-15 beachball, 2026-07-28 crash).
    static var bgThumbnailCaptureTimeoutQuarantineThreshold: Int { int("bgThumbnailCaptureTimeoutQuarantineThreshold", default: 3) }
    static var bgThumbnailCaptureQuarantineMs: Int { int("bgThumbnailCaptureQuarantineMs", default: 300000) }
    // Global back-pressure: pause ALL background captures when WindowServer stops
    // servicing them — a burst of capture timeouts (>= expiry threshold within the
    // 60s rolling window) or a sustained high capture round-trip latency. This is
    // the systemic safety net above the per-window quarantine: if WindowServer
    // starts wedging across the board, stop feeding it immediately rather than
    // waiting out per-window timeout streaks.
    static var bgThumbnailOverloadPauseEnabled: Bool { bool("bgThumbnailOverloadPauseEnabled", default: true) }
    static var bgThumbnailOverloadExpiryThreshold: Int { int("bgThumbnailOverloadExpiryThreshold", default: 5) }
    static var bgThumbnailCaptureLatencyOverloadMs: Int { int("bgThumbnailCaptureLatencyOverloadMs", default: 2000) }
    // Circuit-breaker timing: how long to pause (open) before probing with one
    // capture, and how long to wait for that probe before declaring it hung.
    static var bgThumbnailOverloadCooldownMs: Int { int("bgThumbnailOverloadCooldownMs", default: 15000) }
    static var bgThumbnailOverloadProbeTimeoutMs: Int { int("bgThumbnailOverloadProbeTimeoutMs", default: 25000) }
    // Hold ALL thumbnail captures for the entire span the display is asleep or the
    // screen is locked (vs. the fixed transition pause). WindowServer isn't
    // compositing then, so captures strand server-side and flush as a herd on
    // wake — the 2026-07-15 unlock beachball.
    static var bgThumbnailDisplayOffHoldEnabled: Bool { bool("bgThumbnailDisplayOffHoldEnabled", default: true) }
    // Stop AltTab's own window captures while ANOTHER app is screen-recording / sharing (a held
    // ScreenCaptureKit stream, seen as WindowServer's "screen watcher present" byte; see
    // ScreenCaptureGuard). 2026-11-09: OBS recording a Teams call (display stream + window stream)
    // while every switcher open fired ~16 visible + ~250 deferred captures (40-55/s through
    // replayd, each with a TCC check) — ~2,000 `timed out fence` errors in WindowServer, a laggy
    // mouse and beachballs. The capture breaker never tripped (captures still completed), so this
    // is a separate net. Active: no background / session-source captures; with the switcher open, each
    // tile in view once per opening, at most Burst at once and PerSec a second after that, none captured
    // less than MinAgeMs ago (the selected one: SelectedMinIntervalMs), and one per half second while our
    // own captures take longer than SlowLatencyMs (`ForeignCaptureBudget`; a stream can be light and last
    // for days, REL-121). The byte must read true for ConfirmMs (samples overlapping our own captures are
    // ignored: our SCK screenshots blip it) and false for ReleaseMs before captures resume; for
    // CatchUpMs after that, background captures are capped at CatchUpPerTick per 500ms tick
    // (every window is overdue). Needs the background refresher's tick for the confirmation.
    static var screenCaptureGuardEnabled: Bool { bool("screenCaptureGuardEnabled", default: true) }
    static var screenCaptureGuardConfirmMs: Int { int("screenCaptureGuardConfirmMs", default: 1000) }
    static var screenCaptureGuardReleaseMs: Int { int("screenCaptureGuardReleaseMs", default: 3000) }
    static var screenCaptureGuardSelectedMinIntervalMs: Int { int("screenCaptureGuardSelectedMinIntervalMs", default: 2000) }
    static var screenCaptureGuardBurst: Int { int("screenCaptureGuardBurst", default: 32) }
    static var screenCaptureGuardPerSec: Int { int("screenCaptureGuardPerSec", default: 4) }
    static var screenCaptureGuardMinAgeMs: Int { int("screenCaptureGuardMinAgeMs", default: 5000) }
    static var screenCaptureGuardSlowLatencyMs: Int { int("screenCaptureGuardSlowLatencyMs", default: 250) }
    static var screenCaptureGuardCatchUpMs: Int { int("screenCaptureGuardCatchUpMs", default: 30000) }
    static var screenCaptureGuardCatchUpPerTick: Int { int("screenCaptureGuardCatchUpPerTick", default: 2) }
    // When CGSOrderWindow fails to raise a native target above a different app
    // frozen on top (a degraded WindowServer, e.g. post-watchdog-kill), escalate
    // to NSRunningApplication.activate — an independent path that can succeed when
    // the CGS order request is silently dropped. Scoped to cross-app blockers so
    // it can't dismiss a same-app child popup.
    static var zOrderDegradedRecoveryEnabled: Bool { bool("zOrderDegradedRecoveryEnabled", default: true) }
    // Track focus moving between windows of the already-active app (click on a
    // sibling window, Cmd+`, closing the key window). Off = pre-fix behaviour:
    // those AX notifications are dropped and recency only catches up with the
    // frontmost window at the next switcher session. Emergency lever only, in
    // case a Coherence app's spurious sibling focus events disturb recency.
    static var inAppFocusEventsEnabled: Bool { bool("inAppFocusEventsEnabled", default: true) }
    // When the brute-force AX window scan times out, look longer for on-screen
    // windows it missed (REL-118). Off until it has been tried live: a longer
    // scan holds one of the two fast AX slots for up to 400 ms.
    static var axCgWindowReconcileEnabled: Bool { bool("axCgWindowReconcileEnabled", default: false) }
    static var bgThumbnailCoherenceEnabled: Bool { bool("bgThumbnailCoherenceEnabled", default: true) }
    // Trailing-edge coalescing interval for the high-frequency AX window
    // move/resize notification storm (a live drag/resize fires these at the
    // event rate — tens to >100/sec, each otherwise costing pid()/cgWindowId()/
    // attributes() AX IPC round-trips, which are especially slow for Parallels
    // guest windows). We only care about the FINAL geometry, so we run the
    // first event immediately (leading edge) and coalesce the rest into one
    // trailing call per interval. The event is still queued (the trailing call
    // re-reads live geometry) — just not processed at high frequency.
    static var axWindowGeometryThrottleMs: Int { int("axWindowGeometryThrottleMs", default: 500) }
    /// Shortcut `index` shows only the windows sharing this attribute with the window in front
    /// (WindowGroups); "" = not grouped. E.g. `defaults write com.lwouis.alt-tab-macos windowGroupAttribute3 machine`.
    static func windowGroupAttribute(_ index: Int) -> String {
        string(Preferences.indexToName("windowGroupAttribute", index), default: "").trimmingCharacters(in: .whitespaces)
    }
    /// The JSON files window attributes are read from (WindowGroups): an array, or one string of paths
    /// separated by newlines or commas; `~` is expanded.
    static var windowAttributesFiles: [String] {
        let value = UserDefaults.standard.object(forKey: "windowAttributesFiles")
        let paths = (value as? [String]) ?? (value as? String).map { $0.components(separatedBy: CharacterSet(charactersIn: "\n,")) } ?? []
        return paths.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }
    /// fn is shortcut `index`'s hold key, in place of its recorded Hold shortcut (a recorded shortcut
    /// cannot carry fn). Read when the shortcuts are applied (launch, or a shortcut change in Settings).
    static func holdKeyIsFn(_ index: Int) -> Bool { bool(Preferences.indexToName("holdKeyIsFn", index), default: false) }

    private static func bool(_ key: String, default defaultValue: Bool) -> Bool {
        guard let value = UserDefaults.standard.object(forKey: key) else { return defaultValue }
        if let boolValue = value as? Bool { return boolValue }
        if let numberValue = value as? NSNumber { return numberValue.boolValue }
        if let stringValue = value as? String { return Bool(stringValue) ?? defaultValue }
        return defaultValue
    }

    private static func string(_ key: String, default defaultValue: String) -> String {
        UserDefaults.standard.string(forKey: key) ?? defaultValue
    }

    private static func double(_ key: String, default defaultValue: Double) -> Double {
        guard let value = UserDefaults.standard.object(forKey: key) else { return defaultValue }
        if let numberValue = value as? NSNumber { return numberValue.doubleValue }
        if let stringValue = value as? String { return Double(stringValue) ?? defaultValue }
        return defaultValue
    }

    private static func int(_ key: String, default defaultValue: Int) -> Int {
        guard let value = UserDefaults.standard.object(forKey: key) else { return defaultValue }
        if let intValue = value as? Int { return intValue }
        if let numberValue = value as? NSNumber { return numberValue.intValue }
        if let stringValue = value as? String { return Int(stringValue) ?? defaultValue }
        return defaultValue
    }
}

struct ExceptionEntry: Codable {
    var bundleIdentifier: String
    var hide: ExceptionHidePreference
    var ignore: ExceptionIgnorePreference
    var windowTitleContains: String?
}
