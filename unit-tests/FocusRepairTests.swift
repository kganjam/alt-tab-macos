import XCTest

final class FocusRepairTests: XCTestCase {
    private typealias F = FocusRepairTestable

    /// 2026-12-28 00:34:32: alt-tab to an iTerm window on Desktop 1, then swipes towards Desktop 4. The windows of the
    /// Desktops passing by were above the target, so it was put in front again four times, and iTerm took the user back.
    func testASwipeIsNotFought() {
        XCTAssertEqual(F.hold(wasShown: true, sliding: true, shown: [1], target: [1]), .sliding)
        XCTAssertEqual(F.hold(wasShown: true, sliding: false, shown: [1], target: [1], blocker: [4]), .passing, "without macOS saying so")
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

    /// 2026-12-28 07:05:14.778: alt-tab to an iTerm window, which iTerm brought forward 1.049 s later. It was asked again
    /// 0.298, 0.516, 0.899 and 1.097 s after the switch, did each of those in turn, the last 2.371 s after it, and took
    /// the user back from the Desktop they had swiped to.
    func testAnAppThatHasNotAnsweredIsNotAskedAgain() {
        let decisions = [0.298, 0.516, 0.899, 1.097].map {
            F.again(sinceAnswer: $0 < 1.049 ? nil : $0 - 1.049, appInFront: true, sinceAgain: nil, spacing: 0.2)
        }
        XCTAssertEqual(decisions, [.unanswered, .unanswered, .unanswered, .tooSoon])
    }

    func testAnAppThatAnsweredIsAskedAgainForAWindowStillNotOnTop() {
        XCTAssertEqual(F.again(sinceAnswer: 0.15, appInFront: true, sinceAgain: nil, spacing: 0.2), .ask)
        XCTAssertEqual(F.again(sinceAnswer: 0.15, appInFront: true, sinceAgain: 0.18, spacing: 0.2), .tooSoon)
        XCTAssertEqual(F.again(sinceAnswer: 0.15, appInFront: true, sinceAgain: 0.25, spacing: 0.2), .ask)
        XCTAssertEqual(F.again(sinceAnswer: 0.15, appInFront: true, sinceAgain: 0.18, spacing: 0), .ask, "no spacing set")
    }

    /// A Parallels window comes back on top 10 to 50 ms after a switch away from it, too soon to wait for.
    func testNoSettlingAfterAParallelsWindow() {
        XCTAssertEqual(F.again(sinceAnswer: 0.01, appInFront: true, sinceAgain: nil, spacing: 0.2), .tooSoon)
        XCTAssertEqual(F.again(sinceAnswer: 0.01, appInFront: true, sinceAgain: nil, spacing: 0.2, settling: 0), .ask)
        XCTAssertEqual(F.again(sinceAnswer: nil, appInFront: true, sinceAgain: nil, spacing: 0.2, settling: 0), .unanswered)
    }

    /// Another app took the front (a Parallels one raises itself late): the target's gets it back, answered or not.
    func testAnotherAppInFrontIsAnswered() {
        XCTAssertEqual(F.again(sinceAnswer: nil, appInFront: false, sinceAgain: nil, spacing: 0.2), .ask)
        XCTAssertEqual(F.again(sinceAnswer: 0.01, appInFront: false, sinceAgain: nil, spacing: 0.2), .ask)
        XCTAssertEqual(F.again(sinceAnswer: nil, appInFront: false, sinceAgain: 0.1, spacing: 0.2), .tooSoon)
        XCTAssertEqual(F.again(sinceAnswer: nil, appInFront: true, sinceAgain: 0.3, spacing: 0.2), .unanswered)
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
