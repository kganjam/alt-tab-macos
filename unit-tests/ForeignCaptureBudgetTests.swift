import XCTest

final class ForeignCaptureBudgetTests: XCTestCase {
    private typealias Candidate = ForeignCaptureBudget.Candidate
    private var budget = ForeignCaptureBudget()
    private var now = 10_000.0

    private func tiles(_ wids: ClosedRange<UInt32>, capturedAgo: Double? = 60, inView: Bool = true) -> [Candidate] {
        wids.map { Candidate(wid: $0, capturedAt: capturedAgo.map { now - $0 } ?? 0, isInView: inView) }
    }

    private func admit(_ candidates: [Candidate], selected: UInt32? = nil, isUnderPressure: Bool = false) -> [UInt32] {
        budget.admit(candidates, selected: selected, isUnderPressure: isUnderPressure, now: now)
    }

    func testEveryTileInViewIsCapturedOnOpen() throws {
        XCTAssertEqual(Set(admit(tiles(1...16), selected: 2)), Set(1...16))
    }

    func testTheSelectedWindowIsFirst() throws {
        XCTAssertEqual(admit(tiles(1...16), selected: 9).first, 9)
    }

    func testTheOtherWindowsGetOnlyWhatIsLeft() throws {
        XCTAssertEqual(admit(tiles(1...16)).count, 16)
        XCTAssertEqual(admit(tiles(100...350, inView: false)).count, 16)
        XCTAssertEqual(admit(tiles(400...650, inView: false)).count, 0)
    }

    func testTilesInViewComeBeforeOlderOnesOutOfView() throws {
        let admitted = admit(tiles(100...350, capturedAgo: nil, inView: false) + tiles(1...20))
        XCTAssertEqual(Set(admitted.prefix(20)), Set(1...20))
        XCTAssertEqual(admitted.count, 32)
    }

    func testWithoutAPictureFirstThenTheOldest() throws {
        budget.burst = 3
        let candidates = tiles(1...1, capturedAgo: 10) + tiles(2...2, capturedAgo: 900) + tiles(3...3, capturedAgo: nil) + tiles(4...4, capturedAgo: 100)
        XCTAssertEqual(admit(candidates), [3, 2, 4])
    }

    func testAFreshTileIsLeftAlone() throws {
        XCTAssertEqual(admit(tiles(1...4, capturedAgo: 3) + tiles(5...6)), [5, 6])
    }

    /// Opened every second for a minute with 300 windows: 18,000 captures without a budget.
    func testManyOpensStayWithinTheRate() throws {
        var capturedAt = [UInt32: Double]()
        var count = 0
        for _ in 0..<60 {
            let candidates = (1...300).map { Candidate(wid: $0, capturedAt: capturedAt[$0] ?? 0, isInView: $0 <= 16) }
            let admitted = admit(candidates, selected: 2)
            admitted.forEach { capturedAt[$0] = now }
            count += admitted.count
            now += 1
        }
        XCTAssertLessThanOrEqual(count, 32 + 59 * 4 + 30)
        XCTAssertTrue((1...16).allSatisfy { now - (capturedAt[$0] ?? 0) < 12 })
    }

    func testAWindowThatNeverYieldsAPictureWaitsItsTurn() throws {
        budget.burst = 2
        XCTAssertEqual(Set(admit(tiles(1...2, capturedAgo: nil))), [1, 2])
        now += 10
        // 1 and 2 were tried 10 s ago and have none still; 3 and 4 have older pictures
        XCTAssertEqual(Set(admit(tiles(1...2, capturedAgo: nil) + tiles(3...4, capturedAgo: 60))), [3, 4])
    }

    func testWhatWasJustAskedForIsNotAskedForAgain() throws {
        XCTAssertEqual(admit(tiles(1...4)).count, 4)
        now += 1
        XCTAssertEqual(admit(tiles(1...4)).count, 0)
        now += 1.5
        XCTAssertEqual(admit(tiles(1...4)).count, 4)
    }

    func testUnderPressureOnlyTheSelectedWindow() throws {
        XCTAssertEqual(admit(tiles(1...16), selected: 5, isUnderPressure: true), [5])
        now += 1
        XCTAssertEqual(admit(tiles(1...16), selected: 5, isUnderPressure: true), [])
        now += 1
        XCTAssertEqual(admit(tiles(1...16), selected: 5, isUnderPressure: true), [5])
    }

    func testTheSelectedWindowIsCapturedWithTheBudgetSpent() throws {
        XCTAssertEqual(admit(tiles(100...350)).count, 32)
        XCTAssertEqual(admit(tiles(1...16, capturedAgo: 1), selected: 7), [7])
    }

    func testTheBudgetComesBack() throws {
        XCTAssertEqual(admit(tiles(1...100)).count, 32)
        now += 4
        XCTAssertEqual(admit(tiles(101...200)).count, 16)
        now += 100
        XCTAssertEqual(admit(tiles(201...300)).count, 32)
    }
}
