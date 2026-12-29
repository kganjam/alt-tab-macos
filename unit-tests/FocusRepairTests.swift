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

    /// 2026-12-28 22:52:31: from OneNote (6727) on Desktop 6 to an iTerm window (759) on Desktop 3 by `--focus`, nobody
    /// at the keyboard. The slide ended after 0.439 s, macOS gave the front to OneNote, last in front on Desktop 3, AltTab
    /// put iTerm back, OneNote took the front again 0.634 s after the switch, and AltTab, knowing no source, let it.
    func testTheAppLeftDoesNotEndTheSwitch() {
        XCTAssertTrue(F.cameWithTheSwitch(front: 6727, target: 759, source: 6727, landed: nil, inputSince: false))
        XCTAssertFalse(F.cameWithTheSwitch(front: 6727, target: 759, source: nil, landed: nil, inputSince: false), "as it was: nothing known")
        XCTAssertFalse(F.cameWithTheSwitch(front: 6727, target: 759, source: 6727, landed: 6727, inputSince: true), "the user went back to it")
    }

    /// 2026-12-28 19:07:37 and 19:26:29: from OneNote on Desktop 4 to Edge (2339) on Desktop 3. The front went to iTerm (759),
    /// last in front there, 0.41 s after the switch. After a click in Gestalt OneNote is such an app too: the source is Gestalt.
    func testTheAppMacOSGivesTheFrontToOnArrivalDoesNotEndTheSwitch() {
        XCTAssertTrue(F.isLanding(crossed: true, sinceArrival: 0.003, sinceSwitch: 0.413))
        XCTAssertTrue(F.isLanding(crossed: true, sinceArrival: nil, sinceSwitch: 0.427), "told of the app before the Desktop")
        XCTAssertTrue(F.cameWithTheSwitch(front: 759, target: 2339, source: 6727, landed: 759, inputSince: false))
        XCTAssertTrue(F.cameWithTheSwitch(front: 6727, target: 759, source: 1111, landed: 6727, inputSince: false), "from Gestalt")
    }

    func testAnAppThatComesLaterOrOnTheSameDesktopIsNotFromArriving() {
        XCTAssertFalse(F.isLanding(crossed: false, sinceArrival: nil, sinceSwitch: 0.1), "the target's Desktop was shown already")
        XCTAssertFalse(F.isLanding(crossed: true, sinceArrival: 1.148, sinceSwitch: 1.743), "2026-12-28 19:27:05: the App Store asks for a password")
        XCTAssertFalse(F.isLanding(crossed: true, sinceArrival: nil, sinceSwitch: 1.6), "never arrived")
    }

    /// 2026-12-28 22:41:01: from OneNote to Safari, and a screenshot taken half a second later.
    func testAThirdAppStillEndsTheSwitch() {
        XCTAssertFalse(F.cameWithTheSwitch(front: 37490, target: 768, source: 6727, landed: nil, inputSince: false))
        XCTAssertFalse(F.cameWithTheSwitch(front: 768, target: 768, source: 768, landed: nil, inputSince: false), "another window of the target's app")
    }

    /// 2026-12-28 18:02:14: a click in Gestalt asked for a OneNote window, and 0.086 s later that click ended the switch.
    func testTheClickOrKeyThatAskedForTheSwitchIsNotWhatTheUserDidNext() {
        XCTAssertFalse(F.follows(100.0, 100.1))
        XCTAssertFalse(F.follows(100.03, 100.0), "told of it after the switch")
        XCTAssertTrue(F.follows(100.4, 100.0))
        XCTAssertFalse(F.follows(0, 100), "none yet")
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
