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

    /// 2026-12-28 22:52:31: from OneNote on Desktop 6 to an iTerm window on Desktop 3 by `--focus`, nobody at the keyboard.
    /// The slide ended after 0.439 s, macOS gave the front to OneNote, last in front on Desktop 3, AltTab put iTerm back,
    /// OneNote took the front again 0.634 s after the switch, and AltTab, knowing no source, let it.
    func testAParallelsAppThatRaisesItselfDoesNotEndTheSwitch() {
        for at in [0.45, 0.65, 0.77, 1.03, 2.4] {
            let front = F.Front(isSource: true, isParallels: true, sinceSwitch: at, sinceArrival: at - 0.439)
            XCTAssertTrue(F.cameWithTheSwitch(front), "\(at)")
            XCTAssertFalse(F.isTheUsers(front), "\(at)")
        }
        XCTAssertTrue(F.isTheUsers(F.Front(sinceSwitch: 0.634, sinceArrival: 0.195)), "as it was: nothing known of it")
        let later = F.Front(isSource: true, isParallels: true, sinceSwitch: 3.2, sinceArrival: 2.76)
        XCTAssertTrue(F.isTheUsers(later) && !F.cameWithTheSwitch(later), "opened again by Spotlight: checks go on until 6.5 s")
    }

    /// 2026-12-29 02:32:19.887: from OneNote to Edge. 2.9 s later OneNote closed a pop-up and with it put its window above
    /// Edge's, which kept the front.
    func testAParallelsWindowAboveTheTargetWithoutTheKeyboardIsNotTheUsers() {
        let front = F.Front(isSource: true, isParallels: true, targetHasFront: true, sinceSwitch: 3.07, sinceArrival: 3.07)
        XCTAssertFalse(F.isTheUsers(front))
        XCTAssertTrue(F.cameWithTheSwitch(front))
    }

    /// The same with a click in the target in between: OneNote still comes by itself, unless the click is what brings it.
    func testAClickInTheTargetDoesNotLetTheParallelsAppBackLater() {
        let front = F.Front(isSource: true, isParallels: true, inputSince: true, sinceSwitch: 0.651, sinceArrival: 0.212)
        XCTAssertFalse(F.isTheUsers(front))
        XCTAssertFalse(F.isTheUsers(F.Front(isLanded: true, isParallels: true, inputSince: true, sinceSwitch: 0.651, sinceArrival: 0.212)), "after a click in Gestalt")
        XCTAssertFalse(F.cameWithTheSwitch(front), "a click or key moments ago ends it, as before")
    }

    /// From Safari to OneNote by a hotkey (`--focus`), and back 1.2 s later by fn+S, of which AltTab sees fn at most.
    func testAMacAppTheUserWentBackToEndsTheSwitch() {
        for input in [false, true] {
            let front = F.Front(isSource: true, inputSince: input, sinceSwitch: 1.2, sinceArrival: 1.2)
            XCTAssertFalse(F.cameWithTheSwitch(front))
            XCTAssertTrue(F.isTheUsers(front))
        }
        XCTAssertFalse(F.isTheUsers(F.Front(isSource: true, bySwitcher: true, sinceSwitch: 1.2, sinceArrival: 1.2)), "from the switcher, as before")
        XCTAssertFalse(F.isTheUsers(F.Front(isSource: true, isTargetsApp: true, sinceSwitch: 1.2, sinceArrival: 1.2)), "another window of the same app")
        XCTAssertTrue(F.isTheUsers(F.Front(isSource: true, isTargetsApp: true, inputSince: true, sinceSwitch: 1.2, sinceArrival: 1.2)), "gone to by ⌘`")
    }

    /// 2026-12-28 18:02:14, 20:23:18 and 23:33:11: the app left was only still in front, 4 to 86 ms after the switch.
    func testAMacAppStillInFrontDoesNotEndTheSwitch() {
        XCTAssertTrue(F.cameWithTheSwitch(F.Front(isSource: true, targetWasOnTop: false, sinceSwitch: 0.086, sinceArrival: 0.086)))
        XCTAssertTrue(F.cameWithTheSwitch(F.Front(isSource: true, targetWasOnTop: false, sinceSwitch: 0.844, sinceArrival: 0.844)), "the target's app is busy")
        XCTAssertTrue(F.cameWithTheSwitch(F.Front(isSource: true, sinceSwitch: 0.6, sinceArrival: nil)), "the Desktop is still sliding")
        XCTAssertTrue(F.cameWithTheSwitch(F.Front(isSource: true, sinceSwitch: 0.8, sinceArrival: 0.36)), "just arrived")
    }

    /// 2026-12-28 19:07:37 and 19:26:29: from OneNote on Desktop 4 to Edge on Desktop 3. The front went to iTerm, last in
    /// front there, 0.41 s after the switch. After a click in Gestalt OneNote is such an app too: the source is Gestalt.
    func testTheAppMacOSGivesTheFrontToOnArrivalDoesNotEndTheSwitch() {
        XCTAssertTrue(F.isLanding(sinceArrival: 0.003))
        XCTAssertTrue(F.cameWithTheSwitch(F.Front(isLanded: true, sinceSwitch: 0.413, sinceArrival: 0.003)))
        XCTAssertTrue(F.cameWithTheSwitch(F.Front(isLanded: true, sinceSwitch: 0.54, sinceArrival: 0.13)), "put back within 0.13 s")
        XCTAssertFalse(F.cameWithTheSwitch(F.Front(isLanded: true, sinceSwitch: 1.5, sinceArrival: 1.09)), "opened by a hotkey later")
        XCTAssertTrue(F.isTheUsers(F.Front(isLanded: true, sinceSwitch: 1.5, sinceArrival: 1.09)))
        XCTAssertTrue(F.cameWithTheSwitch(F.Front(isLanded: true, isParallels: true, sinceSwitch: 1.5, sinceArrival: 1.09)), "OneNote raises itself again")
    }

    func testAnAppThatComesBeforeOrLongAfterTheDesktopIsNotFromArriving() {
        XCTAssertFalse(F.isLanding(sinceArrival: nil), "on the way: asked for by the user, or on a third Desktop")
        XCTAssertFalse(F.isLanding(sinceArrival: 1.148), "2026-12-28 19:27:05: the App Store asks for a password")
    }

    /// 2026-12-28 22:41:01: from OneNote to Safari, and a screenshot taken half a second later.
    func testAThirdAppStillEndsTheSwitch() {
        let front = F.Front(sinceSwitch: 0.5, sinceArrival: 0.5)
        XCTAssertFalse(F.cameWithTheSwitch(front))
        XCTAssertTrue(F.isTheUsers(front))
        XCTAssertFalse(F.isTheUsers(F.Front(sinceSwitch: 0.3, sinceArrival: 0.3)), "too soon to tell")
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
