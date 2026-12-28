import Cocoa

class Spaces {
    static var currentSpaceId = CGSSpaceID(1)
    static var currentSpaceIndex = SpaceIndex(1)
    static var visibleSpaces = [CGSSpaceID]()
    static var screenSpacesMap = [ScreenUuid: [CGSSpaceID]]()
    static var idsAndIndexes = [(CGSSpaceID, SpaceIndex)]()
    static var lastRefreshAt: CFAbsoluteTime = 0

    static func isSingleSpace() -> Bool {
        return idsAndIndexes.count == 1
    }

    static func windowsInSpaces(_ spaceIds: [CGSSpaceID], _ includeInvisible: Bool = true) -> [CGWindowID] {
        var set_tags = ([] as CGSCopyWindowsTags).rawValue
        var clear_tags = ([] as CGSCopyWindowsTags).rawValue
        var options = [.screenSaverLevel1000] as CGSCopyWindowsOptions
        if includeInvisible {
            options = [options, .invisible1, .invisible2]
        }
        return CGSCopyWindowsWithOptionsAndTags(CGS_CONNECTION, 0, spaceIds as CFArray, options.rawValue, &set_tags, &clear_tags) as! [CGWindowID]
    }

    /// The Spaces shown now, one per display, and whether a display is going from one to another. Read from
    /// WindowServer, unlike `visibleSpaces`, which is as old as the last refresh. Any thread.
    static func shownNow() -> (shown: Set<CGSSpaceID>, sliding: Bool) {
        var shown = Set<CGSSpaceID>()
        var sliding = false
        for screen in CGSCopyManagedDisplaySpaces(CGS_CONNECTION) as? [NSDictionary] ?? [] {
            if let id = (screen["Current Space"] as? NSDictionary)?["id64"] as? CGSSpaceID { shown.insert(id) }
            guard !sliding, let display = screen["Display Identifier"] as? String else { continue }
            // "Main" when the displays share their Spaces
            let uuid = display == "Main" ? mainDisplayUuid() : display as CFString
            if let uuid { sliding = SLSManagedDisplayIsAnimating(CGS_CONNECTION, uuid) }
        }
        return (shown, sliding)
    }

    private static func mainDisplayUuid() -> ScreenUuid? {
        guard let uuid = CGDisplayCreateUUIDFromDisplayID(CGMainDisplayID()) else { return nil }
        return CFUUIDCreateString(nil, uuid.takeRetainedValue())
    }

    static func refresh() {
        refreshAllIdsAndIndexes()
        updateCurrentSpace()
        lastRefreshAt = CFAbsoluteTimeGetCurrent()
    }

    private static func updateCurrentSpace() {
        // it seems that in some rare scenarios, some of these values are nil; we wrap to avoid crashing
        if let mainScreen = NSScreen.main,
           let uuid = mainScreen.uuid() {
            currentSpaceId = CGSManagedDisplayGetCurrentSpace(CGS_CONNECTION, uuid)
        }
        currentSpaceIndex = idsAndIndexes.first { (spaceId: CGSSpaceID, _) -> Bool in
            spaceId == currentSpaceId
        }?.1 ?? SpaceIndex(1)
    }

    private static func refreshAllIdsAndIndexes() -> Void {
        idsAndIndexes.removeAll()
        screenSpacesMap.removeAll()
        visibleSpaces.removeAll()
        var spaceIndex = SpaceIndex(1)
        (CGSCopyManagedDisplaySpaces(CGS_CONNECTION) as! [NSDictionary]).forEach { (screen: NSDictionary) in
            var display = screen["Display Identifier"] as! ScreenUuid
            if display as String == "Main", let mainUuid = NSScreen.main?.uuid() {
                display = mainUuid
            }
            (screen["Spaces"] as! [NSDictionary]).forEach { (space: NSDictionary) in
                let spaceId = space["id64"] as! CGSSpaceID
                idsAndIndexes.append((spaceId, spaceIndex))
                screenSpacesMap[display, default: []].append(spaceId)
                spaceIndex += 1
            }
            visibleSpaces.append((screen["Current Space"] as! NSDictionary)["id64"] as! CGSSpaceID)
        }
    }
}

typealias SpaceIndex = Int
