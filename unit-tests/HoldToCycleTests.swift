import XCTest

final class HoldToCycleTests: XCTestCase {
    private let curve = HoldToCycleCurve(minHoldMs: 500, rampMs: 2000, startPerSec: 2, maxPerSec: 5)

    func testNothingRepeatsBeforeTheMinimumHold() throws {
        XCTAssertEqual(curve.msUntilNextStep(heldMs: 0), 500)
        XCTAssertEqual(curve.msUntilNextStep(heldMs: 120), 380)
    }

    func testPaceClimbsFromStartToMaxOverTheRamp() throws {
        XCTAssertEqual(curve.stepsPerSec(heldMs: 500), 2)
        XCTAssertEqual(curve.stepsPerSec(heldMs: 1500), 3.5)
        XCTAssertEqual(curve.stepsPerSec(heldMs: 2500), 5)
        XCTAssertEqual(curve.stepsPerSec(heldMs: 60000), 5)
        XCTAssertEqual(curve.msUntilNextStep(heldMs: 500), 500)
        XCTAssertEqual(curve.msUntilNextStep(heldMs: 2500), 200)
    }

    func testStepsOfAThreeSecondHoldAccelerateThenHoldTheMaxPace() throws {
        let stepTimes = simulatedStepTimes(curve, holdMs: 3000)
        let intervals = zip(stepTimes.dropFirst(), stepTimes).map { $0 - $1 }
        XCTAssertEqual(stepTimes.first, 500)
        XCTAssertEqual(stepTimes.count, 9)
        XCTAssertEqual(intervals, intervals.sorted(by: >))
        XCTAssertEqual(intervals.last ?? 0, 200, accuracy: 0.001)
    }

    func testSettingsAreSanitized() throws {
        let odd = HoldToCycleCurve(minHoldMs: -5, rampMs: -1, startPerSec: 50, maxPerSec: 0)
        XCTAssertEqual(odd.msUntilNextStep(heldMs: 0), 1000 / HoldToCycleCurve.slowestPerSec)
        XCTAssertEqual(HoldToCycleCurve(minHoldMs: 0, rampMs: 0, startPerSec: 1, maxPerSec: 1000).stepsPerSec(heldMs: 0), HoldToCycleCurve.fastestPerSec)
        XCTAssertEqual(HoldToCycleCurve(minHoldMs: 500, rampMs: 2000, startPerSec: 9, maxPerSec: 5).stepsPerSec(heldMs: 500), 5)
    }

    func testDirectionFollowsTheKeysThatAreDown() throws {
        XCTAssertEqual(HoldToCycleTestable.direction(holdIsDown: true, nextIsDown: true, previousIsDown: false), .next)
        XCTAssertEqual(HoldToCycleTestable.direction(holdIsDown: true, nextIsDown: false, previousIsDown: true), .previous)
        XCTAssertEqual(HoldToCycleTestable.direction(holdIsDown: true, nextIsDown: true, previousIsDown: true), .previous)
    }

    func testHoldModifierAloneNeverCycles() throws {
        XCTAssertNil(HoldToCycleTestable.direction(holdIsDown: true, nextIsDown: false, previousIsDown: false))
        XCTAssertNil(HoldToCycleTestable.direction(holdIsDown: false, nextIsDown: true, previousIsDown: true))
    }

    func testAStepNeedsAnUnbrokenHold() throws {
        XCTAssertTrue(HoldToCycleTestable.holdIsUnbroken(heldMs: 250, sawRelease: false, msSinceKeyUp: 900, msSinceModifierChange: 400))
        // ⇧ went down for a backward hold: the modifier change is the press itself
        XCTAssertTrue(HoldToCycleTestable.holdIsUnbroken(heldMs: 250, sawRelease: false, msSinceKeyUp: 900, msSinceModifierChange: 250.4))
        XCTAssertFalse(HoldToCycleTestable.holdIsUnbroken(heldMs: 260, sawRelease: true, msSinceKeyUp: 5000, msSinceModifierChange: 2300))
        XCTAssertFalse(HoldToCycleTestable.holdIsUnbroken(heldMs: 260, sawRelease: false, msSinceKeyUp: 60, msSinceModifierChange: 2300))
        XCTAssertFalse(HoldToCycleTestable.holdIsUnbroken(heldMs: 260, sawRelease: false, msSinceKeyUp: 5000, msSinceModifierChange: 100))
    }

    // 2026-12-22 18:22:54: ⇥ tapped three times during a 500ms main-thread stall; the timer ran 249ms late, before the queued key-ups.
    // 18:39:20: a real hold met a 306ms stall after 13 steps, and must go on once the (empty) queue had its turn
    func testALateTimerLetsQueuedKeyEventsGoFirst() throws {
        XCTAssertTrue(HoldToCycleTestable.needsSettling(lateMs: 249))
        XCTAssertTrue(HoldToCycleTestable.needsSettling(lateMs: 306))
        XCTAssertFalse(HoldToCycleTestable.needsSettling(lateMs: 12))
        XCTAssertTrue(HoldToCycleTestable.holdIsUnbroken(heldMs: 2268, sawRelease: false, msSinceKeyUp: 3797, msSinceModifierChange: 3797))
    }

    private func simulatedStepTimes(_ curve: HoldToCycleCurve, holdMs: Double) -> [Double] {
        var stepTimes = [Double]()
        var now = curve.msUntilNextStep(heldMs: 0)
        while now <= holdMs {
            stepTimes.append(now)
            now += curve.msUntilNextStep(heldMs: now)
        }
        return stepTimes
    }
}
