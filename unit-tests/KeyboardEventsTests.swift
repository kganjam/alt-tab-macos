import XCTest
import ShortcutRecorder

final class KeyboardEventsUtilsTests: XCTestCase {
    func testNativeCommandNumberShortcutsAreReservedForApplications() throws {
        XCTAssertTrue(KeyboardEventsTestable.isNativeCommandNumberShortcut("nextWindowShortcut", Shortcut(keyEquivalent: "⌘1")!))
        XCTAssertTrue(KeyboardEventsTestable.isNativeCommandNumberShortcut("nextWindowShortcut", Shortcut(keyEquivalent: "⌘7")!))
        XCTAssertTrue(KeyboardEventsTestable.isNativeCommandNumberShortcut("nextWindowShortcut", Shortcut(keyEquivalent: "⌘8")!))
        XCTAssertTrue(KeyboardEventsTestable.isNativeCommandNumberShortcut("nextWindowShortcut9", Shortcut(keyEquivalent: "⌘9")!))
        XCTAssertFalse(KeyboardEventsTestable.isNativeCommandNumberShortcut("holdShortcut", Shortcut(keyEquivalent: "⌘1")!))
        XCTAssertFalse(KeyboardEventsTestable.isNativeCommandNumberShortcut("nextWindowShortcut", Shortcut(keyEquivalent: "⌘⇧1")!))
        XCTAssertFalse(KeyboardEventsTestable.isNativeCommandNumberShortcut("nextWindowShortcut", Shortcut(keyEquivalent: "⌘⇥")!))
    }

    // alt-down > tab-down > tab-up > alt-up
    func testMostCommonSequence() throws {
        resetState()
        ModifierFlags.current = [.option]
        handleKeyboardEvent(nil, nil, nil, [.option], false)
        XCTAssertEqual(ControlsTab.shortcutsActionsTriggered, [])
        handleKeyboardEvent(KeyboardEventsTestable.globalShortcutsIds["nextWindowShortcut"], .down, nil, nil, false)
        XCTAssertEqual(ControlsTab.shortcutsActionsTriggered, ["nextWindowShortcut"])
        handleKeyboardEvent(KeyboardEventsTestable.globalShortcutsIds["nextWindowShortcut"], .up, nil, nil, false)
        XCTAssertEqual(ControlsTab.shortcutsActionsTriggered, ["nextWindowShortcut"])
        ModifierFlags.current = []
        handleKeyboardEvent(nil, nil, nil, [], false)
        XCTAssertEqual(ControlsTab.shortcutsActionsTriggered, ["nextWindowShortcut", "holdShortcut"])
    }

    // alt-down > tab-down > alt-up > tab-up
    func testSecondMostCommonSequence() throws {
        resetState()
        ModifierFlags.current = [.option]
        handleKeyboardEvent(nil, nil, nil, [.option], false)
        XCTAssertEqual(ControlsTab.shortcutsActionsTriggered, [])
        handleKeyboardEvent(KeyboardEventsTestable.globalShortcutsIds["nextWindowShortcut"], .down, nil, nil, false)
        XCTAssertEqual(ControlsTab.shortcutsActionsTriggered, ["nextWindowShortcut"])
        ModifierFlags.current = []
        handleKeyboardEvent(KeyboardEventsTestable.globalShortcutsIds["nextWindowShortcut"], .up, nil, nil, false)
        XCTAssertEqual(ControlsTab.shortcutsActionsTriggered, ["nextWindowShortcut", "holdShortcut"])
        handleKeyboardEvent(nil, nil, nil, [], false)
        XCTAssertEqual(ControlsTab.shortcutsActionsTriggered, ["nextWindowShortcut", "holdShortcut"])
    }

    // alt-down > tab-down > alt-up > tab-up
    func testSecondMostCommonSequenceVariation() throws {
        resetState()
        ModifierFlags.current = [.option]
        handleKeyboardEvent(nil, nil, nil, [.option], false)
        XCTAssertEqual(ControlsTab.shortcutsActionsTriggered, [])
        handleKeyboardEvent(KeyboardEventsTestable.globalShortcutsIds["nextWindowShortcut"], .down, nil, nil, false)
        XCTAssertEqual(ControlsTab.shortcutsActionsTriggered, ["nextWindowShortcut"])
        ModifierFlags.current = []
        handleKeyboardEvent(nil, nil, nil, [], false)
        XCTAssertEqual(ControlsTab.shortcutsActionsTriggered, ["nextWindowShortcut", "holdShortcut"])
        handleKeyboardEvent(KeyboardEventsTestable.globalShortcutsIds["nextWindowShortcut"], .up, nil, nil, false)
        XCTAssertEqual(ControlsTab.shortcutsActionsTriggered, ["nextWindowShortcut", "holdShortcut"])
    }

    // alt-down > alt-up > nextWindowShortcut-down
    // under heavy stress, macOS may miss sending us events
    // we poll NSEvent.modifierFlags to try to see if modifiers are up
    func testSequenceWithMissingEventAndWeCanSaveTheDay() throws {
        resetState()
        ModifierFlags.current = [.option]
        handleKeyboardEvent(nil, nil, nil, [.option], false)
        XCTAssertEqual(ControlsTab.shortcutsActionsTriggered, [])
        handleKeyboardEvent(KeyboardEventsTestable.globalShortcutsIds["nextWindowShortcut"], .down, nil, nil, false)
        XCTAssertEqual(ControlsTab.shortcutsActionsTriggered, ["nextWindowShortcut"])
        ModifierFlags.current = []
        handleKeyboardEvent(KeyboardEventsTestable.globalShortcutsIds["nextWindowShortcut"], .up, nil, nil, false)
        XCTAssertEqual(ControlsTab.shortcutsActionsTriggered, ["nextWindowShortcut", "holdShortcut"])
    }

    // alt-down > alt-up > nextWindowShortcut-down
    // under heavy stress, macOS may miss sending us events
    // we poll NSEvent.modifierFlags to try to see if modifiers are up
    func testSequenceWithMissingEventAndWeCanNotSaveTheDay() throws {
        resetState()
        ModifierFlags.current = [.option]
        handleKeyboardEvent(nil, nil, nil, [.option], false)
        XCTAssertEqual(ControlsTab.shortcutsActionsTriggered, [])
        handleKeyboardEvent(KeyboardEventsTestable.globalShortcutsIds["nextWindowShortcut"], .down, nil, nil, false)
        XCTAssertEqual(ControlsTab.shortcutsActionsTriggered, ["nextWindowShortcut"])
        handleKeyboardEvent(KeyboardEventsTestable.globalShortcutsIds["nextWindowShortcut"], .up, nil, nil, false)
        XCTAssertEqual(ControlsTab.shortcutsActionsTriggered, ["nextWindowShortcut"])
    }

    // alt-down > alt-up > nextWindowShortcut-down > nextWindowShortcut-up
    func testOutOfOrderEvents() throws {
        resetState()
        ModifierFlags.current = [.option]
        handleKeyboardEvent(nil, nil, nil, [.option], false)
        XCTAssertEqual(ControlsTab.shortcutsActionsTriggered, [])
        ModifierFlags.current = []
        handleKeyboardEvent(nil, nil, nil, [], false)
        XCTAssertEqual(ControlsTab.shortcutsActionsTriggered, [])
        ModifierFlags.current = [.option]
        handleKeyboardEvent(KeyboardEventsTestable.globalShortcutsIds["nextWindowShortcut"], .down, nil, nil, false)
        XCTAssertEqual(ControlsTab.shortcutsActionsTriggered, ["nextWindowShortcut"])
        ModifierFlags.current = []
        handleKeyboardEvent(KeyboardEventsTestable.globalShortcutsIds["nextWindowShortcut"], .up, nil, nil, false)
        XCTAssertEqual(ControlsTab.shortcutsActionsTriggered, ["nextWindowShortcut", "holdShortcut"])
    }

    // alt-down > tab-down > tab-up > w-down > w-up > alt-up
    func testCloseWindowShortcut() throws {
        resetState()
        ModifierFlags.current = [.option]
        handleKeyboardEvent(nil, nil, nil, [.option], false)
        XCTAssertEqual(ControlsTab.shortcutsActionsTriggered, [])
        handleKeyboardEvent(KeyboardEventsTestable.globalShortcutsIds["nextWindowShortcut"], .down, nil, nil, false)
        XCTAssertEqual(ControlsTab.shortcutsActionsTriggered, ["nextWindowShortcut"])
        handleKeyboardEvent(KeyboardEventsTestable.globalShortcutsIds["nextWindowShortcut"], .up, nil, nil, false)
        XCTAssertEqual(ControlsTab.shortcutsActionsTriggered, ["nextWindowShortcut"])
        handleKeyboardEvent(nil, nil, keycodeMap["w"], [.option], false)
        XCTAssertEqual(ControlsTab.shortcutsActionsTriggered, ["nextWindowShortcut", "closeWindowShortcut"])
        handleKeyboardEvent(nil, nil, nil, [.option], false)
        XCTAssertEqual(ControlsTab.shortcutsActionsTriggered, ["nextWindowShortcut", "closeWindowShortcut"])
        ModifierFlags.current = []
        handleKeyboardEvent(nil, nil, nil, [], false)
        XCTAssertEqual(ControlsTab.shortcutsActionsTriggered, ["nextWindowShortcut", "closeWindowShortcut", "holdShortcut"])
    }

    func testOnReleaseDoNothing() throws {
        resetState()
        Preferences.shortcutStyle = .doNothingOnRelease
        ModifierFlags.current = [.option]
        handleKeyboardEvent(nil, nil, nil, [.option], false)
        XCTAssertEqual(ControlsTab.shortcutsActionsTriggered, [])
        handleKeyboardEvent(KeyboardEventsTestable.globalShortcutsIds["nextWindowShortcut"], .down, nil, nil, false)
        XCTAssertEqual(ControlsTab.shortcutsActionsTriggered, ["nextWindowShortcut"])
        handleKeyboardEvent(KeyboardEventsTestable.globalShortcutsIds["nextWindowShortcut"], .up, nil, nil, false)
        XCTAssertEqual(ControlsTab.shortcutsActionsTriggered, ["nextWindowShortcut"])
        ModifierFlags.current = []
        handleKeyboardEvent(nil, nil, nil, [], false)
        XCTAssertEqual(ControlsTab.shortcutsActionsTriggered, ["nextWindowShortcut"])
    }

    func testOnReleaseToggleSearchModeDoesNotFocus() throws {
        resetState()
        Preferences.shortcutStyle = .searchOnRelease
        ModifierFlags.current = [.option]
        handleKeyboardEvent(nil, nil, nil, [.option], false)
        XCTAssertEqual(ControlsTab.shortcutsActionsTriggered, [])
        handleKeyboardEvent(KeyboardEventsTestable.globalShortcutsIds["nextWindowShortcut"], .down, nil, nil, false)
        XCTAssertEqual(ControlsTab.shortcutsActionsTriggered, ["nextWindowShortcut"])
        handleKeyboardEvent(KeyboardEventsTestable.globalShortcutsIds["nextWindowShortcut"], .up, nil, nil, false)
        XCTAssertEqual(ControlsTab.shortcutsActionsTriggered, ["nextWindowShortcut"])
        ModifierFlags.current = []
        handleKeyboardEvent(nil, nil, nil, [], false)
        XCTAssertEqual(ControlsTab.shortcutsActionsTriggered, ["nextWindowShortcut"])
    }

    // alt-down > tab-down > tab-up > `-down > `-up
    func testTransitionFromOneShortcutToAnother() throws {
        resetState()
        ModifierFlags.current = [.option]
        handleKeyboardEvent(nil, nil, nil, [.option], false)
        XCTAssertEqual(ControlsTab.shortcutsActionsTriggered, [])
        handleKeyboardEvent(KeyboardEventsTestable.globalShortcutsIds["nextWindowShortcut"], .down, nil, nil, false)
        XCTAssertEqual(ControlsTab.shortcutsActionsTriggered, ["nextWindowShortcut"])
        handleKeyboardEvent(KeyboardEventsTestable.globalShortcutsIds["nextWindowShortcut"], .up, nil, nil, false)
        XCTAssertEqual(ControlsTab.shortcutsActionsTriggered, ["nextWindowShortcut"])
        handleKeyboardEvent(nil, nil, keycodeMap["`"], [.option], false)
        XCTAssertEqual(ControlsTab.shortcutsActionsTriggered, ["nextWindowShortcut", "nextWindowShortcut2"])
        handleKeyboardEvent(nil, nil, nil, [.option], false)
        XCTAssertEqual(ControlsTab.shortcutsActionsTriggered, ["nextWindowShortcut", "nextWindowShortcut2"])
        ModifierFlags.current = []
        handleKeyboardEvent(nil, nil, nil, [], false)
        XCTAssertEqual(ControlsTab.shortcutsActionsTriggered, ["nextWindowShortcut", "nextWindowShortcut2", "holdShortcut2"])
    }

    func testShortcutModifierOnlyDoesNotReleaseZOrder() throws {
        resetState()
        XCTAssertFalse(KeyboardEventsTestable.modifierOnlyEventCanReleaseZOrder([.option]))
        handleKeyboardEvent(nil, nil, nil, [.option], false)
        XCTAssertEqual(Windows.releaseKeyboardInputs.count, 1)
        XCTAssertFalse(Windows.releaseKeyboardInputs[0].canReleaseZOrder)
    }

    func testNonShortcutModifierOnlyCanReleaseZOrder() throws {
        resetState()
        XCTAssertTrue(KeyboardEventsTestable.modifierOnlyEventCanReleaseZOrder([.command, .control, .option, .shift]))
    }

    /// 2026-12-28 00:53:24: Gestalt's ⌃⌥⇧ hotkey asked for a switch, and ⌃ went up 72 ms after it.
    func testLettingGoOfAHotkeyIsNoPress() throws {
        resetState()
        for modifiers in [[.control], [.control, .option, .shift], [.option, .shift], [.option], [], [.shift], [], [.function], []] as [NSEvent.ModifierFlags] {
            handleKeyboardEvent(nil, nil, nil, modifiers, false)
        }
        XCTAssertEqual(Windows.releaseKeyboardInputs.map { $0.press }, [.hotkey, .hotkey, .none, .none, .none, .shift, .none, .hotkey, .none])
    }

    // fn-down > F18-down > F18-up > F18-down > F18-up > fn-up, with fn as shortcut 3's hold key
    // (a remapper sends fn+` as F18 with fn kept down)
    func testFnHoldKeyCyclesUntilFnIsReleased() throws {
        resetState()
        useFnHoldShortcut3()
        defer { ControlsTab.shortcuts = ControlsTab.defaultShortcuts }
        ModifierFlags.current = [.function]
        handleKeyboardEvent(nil, nil, nil, [.function], false)
        XCTAssertEqual(ControlsTab.shortcutsActionsTriggered, [])
        handleKeyboardEvent(KeyboardEventsTestable.globalShortcutsIds["nextWindowShortcut3"], .down, nil, nil, false)
        handleKeyboardEvent(KeyboardEventsTestable.globalShortcutsIds["nextWindowShortcut3"], .up, nil, nil, false)
        handleKeyboardEvent(KeyboardEventsTestable.globalShortcutsIds["nextWindowShortcut3"], .down, nil, nil, false)
        handleKeyboardEvent(KeyboardEventsTestable.globalShortcutsIds["nextWindowShortcut3"], .up, nil, nil, false)
        XCTAssertEqual(ControlsTab.shortcutsActionsTriggered, ["nextWindowShortcut3", "nextWindowShortcut3"])
        ModifierFlags.current = []
        handleKeyboardEvent(nil, nil, nil, [], false)
        XCTAssertEqual(ControlsTab.shortcutsActionsTriggered, ["nextWindowShortcut3", "nextWindowShortcut3", "holdShortcut3"])
    }

    // F18 with fn not held (e.g. a real F18 key): the switch happens on the key's release
    func testFnHoldKeyNotDownReleasesOnKeyUp() throws {
        resetState()
        useFnHoldShortcut3()
        defer { ControlsTab.shortcuts = ControlsTab.defaultShortcuts }
        ModifierFlags.current = [.option]
        handleKeyboardEvent(KeyboardEventsTestable.globalShortcutsIds["nextWindowShortcut3"], .down, nil, nil, false)
        handleKeyboardEvent(KeyboardEventsTestable.globalShortcutsIds["nextWindowShortcut3"], .up, nil, nil, false)
        XCTAssertEqual(ControlsTab.shortcutsActionsTriggered, ["nextWindowShortcut3", "holdShortcut3"])
    }

    func testHoldModifiersAreDown() throws {
        let fnHold = ATShortcut(Shortcut(code: .none, modifierFlags: [], characters: nil, charactersIgnoringModifiers: nil), "holdShortcut3", .global, .up, 2, requiresFn: true)
        XCTAssertTrue(fnHold.holdModifiersAreDown([.function]))
        XCTAssertTrue(fnHold.holdModifiersAreDown([.function, .shift]))
        XCTAssertFalse(fnHold.holdModifiersAreDown([.option]))
        XCTAssertFalse(fnHold.holdModifiersAreDown([]))
        let optionHold = ATShortcut(Shortcut(keyEquivalent: "⌥")!, "holdShortcut", .global, .up, 0)
        XCTAssertTrue(optionHold.holdModifiersAreDown([.option]))
        XCTAssertTrue(optionHold.holdModifiersAreDown([.option, .function]))
        XCTAssertFalse(optionHold.holdModifiersAreDown([.function]))
        let emptyHold = ATShortcut(Shortcut(code: .none, modifierFlags: [], characters: nil, charactersIgnoringModifiers: nil), "holdShortcut2", .global, .up, 1)
        XCTAssertFalse(emptyHold.holdModifiersAreDown([.option]))
    }

    private func useFnHoldShortcut3() {
        let empty = Shortcut(code: .none, modifierFlags: [], characters: nil, charactersIgnoringModifiers: nil)
        ControlsTab.shortcuts["holdShortcut3"] = ATShortcut(empty, "holdShortcut3", .global, .up, 2, requiresFn: true)
        ControlsTab.shortcuts["nextWindowShortcut3"] = ATShortcut(Shortcut(code: .f18, modifierFlags: [], characters: nil, charactersIgnoringModifiers: nil), "nextWindowShortcut3", .global, .down)
    }

    // alt-down > tab-down > system key repeats of tab. A running hold sets the pace: the repeats are absorbed, without stepping.
    // Without a hold they step as before, and never start one (a run that ended at the end of the list must not restart)
    func testSystemKeyRepeatsDoNotStepWhileAHoldPacesTheCycling() throws {
        resetState()
        defer { HoldToCycle.holding = false }
        ModifierFlags.current = [.option]
        handleKeyboardEvent(nil, nil, nil, [.option], false)
        handleKeyboardEvent(KeyboardEventsTestable.globalShortcutsIds["nextWindowShortcut"], .down, nil, nil, false)
        XCTAssertEqual(HoldToCycle.triggered, ["nextWindowShortcut"])
        XCTAssertEqual(HoldToCycle.releases, 0)
        HoldToCycle.holding = true
        XCTAssertTrue(handleKeyboardEvent(nil, nil, UInt32(kVK_Tab), [.option], true))
        XCTAssertEqual(ControlsTab.shortcutsActionsTriggered, ["nextWindowShortcut"])
        HoldToCycle.holding = false
        XCTAssertTrue(handleKeyboardEvent(nil, nil, UInt32(kVK_Tab), [.option], true))
        XCTAssertEqual(ControlsTab.shortcutsActionsTriggered, ["nextWindowShortcut", "nextWindowShortcut"])
        handleKeyboardEvent(KeyboardEventsTestable.globalShortcutsIds["nextWindowShortcut"], .up, nil, nil, false)
        XCTAssertEqual(HoldToCycle.releases, 1)
        ModifierFlags.current = []
        handleKeyboardEvent(nil, nil, nil, [], false)
        XCTAssertEqual(HoldToCycle.triggered, ["nextWindowShortcut"])
        XCTAssertEqual(HoldToCycle.releases, 1)
    }

    private func resetState() {
        HoldToCycle.triggered = []
        HoldToCycle.releases = 0
        HoldToCycle.holding = false
        App.app.appIsBeingUsed = false
        App.app.shortcutIndex = 0
        Preferences.shortcutStyle = .focusOnRelease
        ControlsTab.shortcuts.values.forEach { $0.state = .up }
        ControlsTab.shortcutsActionsTriggered = []
        Windows.reset()
        KeyboardEventsTestable.resetForTests()
        ATShortcut.resetForTests()
    }

    private let keycodeMap: [Character: UInt32] = [
        "a": 0x00, "s": 0x01, "d": 0x02, "f": 0x03,
        "h": 0x04, "g": 0x05, "z": 0x06, "x": 0x07,
        "c": 0x08, "v": 0x09, "b": 0x0B, "q": 0x0C,
        "w": 0x0D, "e": 0x0E, "r": 0x0F, "y": 0x10,
        "t": 0x11, "1": 0x12, "2": 0x13, "3": 0x14,
        "4": 0x15, "6": 0x16, "5": 0x17, "=": 0x18,
        "9": 0x19, "7": 0x1A, "-": 0x1B, "8": 0x1C,
        "0": 0x1D, "]": 0x1E, "o": 0x1F, "u": 0x20,
        "[": 0x21, "i": 0x22, "p": 0x23, "l": 0x25,
        "j": 0x26, "'": 0x27, "k": 0x28, ";": 0x29,
        "\\": 0x2A, ",": 0x2B, "/": 0x2C, "n": 0x2D,
        "m": 0x2E, ".": 0x2F, "`": 0x32, " ": 0x31
    ]
}
