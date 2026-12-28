import XCTest

final class FocusRepairTests: XCTestCase {
    private typealias F = FocusRepairTestable

    /// 2026-12-28 00:34:32: alt-tab to an iTerm window on Desktop 1, then swipes towards Desktop 4. The windows of the
    /// Desktops passing by were above the target, so it was put in front again four times, and iTerm took the user back.
    func testASwipeIsNotFought() {
        XCTAssertEqual(F.hold(wasShown: true, sliding: true, shown: [1], target: [1]), .sliding)
        XCTAssertEqual(F.hold(wasShown: true, sliding: false, shown: [1], target: [1], blocker: [4]), .sliding, "without macOS saying so")
        XCTAssertEqual(F.hold(wasShown: true, sliding: false, shown: [4], target: [1], blocker: [4]), .left)
        XCTAssertEqual(F.hold(wasShown: true, sliding: true, shown: [4], target: [1]), .left)
    }

    func testAWindowBuriedOnTheSameDesktopIsStillRaised() {
        XCTAssertNil(F.hold(wasShown: true, sliding: false, shown: [1], target: [1], blocker: [1]))
        XCTAssertNil(F.hold(wasShown: true, sliding: false, shown: [1, 9], target: [9], blocker: [9]), "on another display")
        XCTAssertNil(F.hold(wasShown: true, sliding: false, shown: [1], target: [1, 4], blocker: [1, 4]), "on every Desktop")
    }

    /// 2026-12-28 01:17:21: a window on another Desktop chosen in the switcher. macOS goes there, and nothing holds it.
    func testAWindowOnAnotherDesktopIsWhereTheUserIsGoing() {
        XCTAssertNil(F.hold(wasShown: false, sliding: false, shown: [2055], target: [1905]))
        XCTAssertNil(F.hold(wasShown: false, sliding: true, shown: [2055], target: [1905], blocker: [2055]))
    }

    func testUnknownDesktopsHoldNothing() {
        XCTAssertNil(F.hold(wasShown: true, sliding: true, shown: [], target: [1]))
        XCTAssertNil(F.hold(wasShown: true, sliding: false, shown: [1], target: [], blocker: []))
    }

    /// 2026-12-28 00:02:11: three iTerm windows on Desktops 1904 and 1903 raised in turn, each taking the user along.
    func testOnlySuspectsOnAShownDesktopAreRaised() {
        let suspects: [(wid: UInt32, spaces: [UInt64])] = [(1520980, [1]), (1530756, [1904]), (1522933, [1903]), (7, [])]
        XCTAssertEqual(F.raisable(suspects, sliding: false, shown: [1]), [1520980])
        XCTAssertEqual(F.raisable(suspects, sliding: false, shown: [1903]), [1522933])
        XCTAssertEqual(F.raisable(suspects, sliding: true, shown: [1]), [])
    }

    func testOnlyChromiumHasTheStaleKeyBitBug() {
        XCTAssertTrue(F.usesChromium(bundleId: "com.microsoft.edgemac", frameworks: []))
        XCTAssertTrue(F.usesChromium(bundleId: "com.microsoft.edgemac.Beta", frameworks: []))
        XCTAssertTrue(F.usesChromium(bundleId: "com.google.Chrome.app.cinhimbnkkaeohfgghhklpknlkffjgod", frameworks: []))
        XCTAssertTrue(F.usesChromium(bundleId: "com.microsoft.VSCode", frameworks: ["Electron Framework.framework", "Squirrel.framework"]))
        XCTAssertFalse(F.usesChromium(bundleId: "com.googlecode.iterm2a", frameworks: ["Sparkle.framework", "SwiftyMarkdown.framework"]))
        XCTAssertFalse(F.usesChromium(bundleId: "com.apple.Safari", frameworks: []))
        XCTAssertFalse(F.usesChromium(bundleId: nil, frameworks: []))
    }
}
