import XCTest

final class ForeignCaptureBudgetTests: XCTestCase {
    private typealias Candidate = ForeignCaptureBudget.Candidate
    private var budget = ForeignCaptureBudget()
    private var now = 10_000.0
    /// What the captures let through gave: window id -> when.
    private var pictures = [UInt32: Double]()

    override func setUp() {
        budget = ForeignCaptureBudget()
        now = 10_000
        pictures = [:]
        budget.begin(now: now)
    }

    private func age(_ wids: ClosedRange<UInt32>, _ seconds: Double) {
        wids.forEach { pictures[$0] = now - seconds }
    }

    /// One request for these tiles; `yields`: whether the captures arrive.
    @discardableResult
    private func ask(_ wids: ClosedRange<UInt32>, selected: UInt32? = nil, atMost: Int = .max, yields: Bool = true) -> [UInt32] {
        let admitted = budget.admit(wids.map { Candidate(wid: $0, capturedAt: pictures[$0] ?? 0) }, selected: selected, atMost: atMost, now: now)
        if yields { admitted.forEach { pictures[$0] = now + 0.05 } }
        return admitted
    }

    private func reopen(after seconds: Double) {
        now += seconds
        budget.begin(now: now)
    }

    /// The switcher stays open: a request every half second.
    @discardableResult
    private func stayOpen(_ wids: ClosedRange<UInt32>, for seconds: Double, selected: UInt32? = nil, atMost: Int = .max) -> Int {
        var count = 0
        for _ in 0..<Int(seconds * 2) {
            now += 0.5
            count += ask(wids, selected: selected, atMost: atMost).count
        }
        return count
    }

    func testEveryTileInViewIsCapturedOnOpening() throws {
        age(1...16, 60)
        XCTAssertEqual(Set(ask(1...16, selected: 2)), Set(1...16))
    }

    func testTheSelectedWindowIsFirst() throws {
        XCTAssertEqual(ask(1...16, selected: 9).first, 9)
    }

    func testWithoutAPictureFirstThenTheOldest() throws {
        age(1...1, 10)
        age(2...2, 900)
        age(4...4, 100)
        budget.burst = 3
        XCTAssertEqual(ask(1...4), [3, 2, 4])
    }

    func testOncePerOpening() throws {
        age(1...16, 60)
        ask(1...16, selected: 2)
        XCTAssertEqual(stayOpen(1...16, for: 60, selected: 2), 0)
        reopen(after: 10)
        XCTAssertEqual(ask(1...16, selected: 2).count, 16)
    }

    func testAPictureOfAMomentAgoIsNewEnough() throws {
        age(1...4, 3)
        age(5...6, 60)
        XCTAssertEqual(Set(ask(1...6)), [5, 6])
    }

    func testMoreTilesThanTheBudgetAreAllCapturedInTheEnd() throws {
        age(1...60, 600)
        XCTAssertEqual(ask(1...60).count, 32)
        XCTAssertEqual(stayOpen(1...60, for: 8), 28)
    }

    /// Resting on a project 1 s after opening brings in 20 other tiles.
    func testTilesBroughtInByAPreviewAreCaptured() throws {
        age(1...16, 60)
        age(101...120, 600)
        ask(1...16)
        now += 1
        XCTAssertGreaterThanOrEqual(ask(101...120).count, 16)
        stayOpen(101...120, for: 1.5)
        XCTAssertTrue((101...120).allSatisfy { now - (pictures[$0] ?? 0) < 3 })
    }

    /// Closing 80 ms after opening drops the captures; opening again a second later must ask for them again.
    func testCapturesDroppedByClosingAreAskedForAgain() throws {
        age(1...16, 60)
        XCTAssertEqual(ask(1...16, selected: 2, yields: false).count, 16)
        reopen(after: 0.93)
        XCTAssertEqual(ask(1...16, selected: 2).count, 16)
    }

    func testAWindowThatNeverYieldsAPictureDoesNotHoldUpTheOthers() throws {
        age(11...20, 60)
        budget.burst = 4
        for _ in 0..<20 {
            let admitted = budget.admit((1...20).map { Candidate(wid: $0, capturedAt: pictures[$0] ?? 0) }, selected: nil, atMost: 1, now: now)
            admitted.filter { $0 > 10 }.forEach { pictures[$0] = now }
            now += 0.5
        }
        XCTAssertTrue((11...20).allSatisfy { now - (pictures[$0] ?? 0) < 11 })
    }

    func testWhatWasJustAskedForIsNotAskedForAgain() throws {
        age(1...4, 60)
        XCTAssertEqual(ask(1...4, yields: false).count, 4)
        now += 1
        XCTAssertEqual(ask(1...4, yields: false).count, 0)
        now += 4
        XCTAssertEqual(ask(1...4).count, 4)
    }

    func testOneAtATimeWhileCapturesAreSlow() throws {
        age(1...16, 60)
        XCTAssertEqual(ask(1...16, selected: 5, atMost: 1).count, 2)
        XCTAssertEqual(stayOpen(1...16, for: 7, selected: 5, atMost: 1), 14)
    }

    func testOnlyTheSelectedWindowWhileCapturesNeverComeBack() throws {
        age(1...16, 60)
        XCTAssertEqual(ask(1...16, selected: 5, atMost: 0), [5])
    }

    func testTheSelectedWindowIsCapturedWithTheBudgetSpent() throws {
        age(1...16, 60)
        XCTAssertEqual(ask(100...350).count, 32)
        XCTAssertEqual(ask(1...16, selected: 7), [7])
    }

    /// 60 openings, one a second, each on another 16 tiles.
    func testManyOpeningsStayWithinTheRate() throws {
        var count = 0
        for i in 0..<60 {
            reopen(after: 1)
            count += ask(UInt32(i) * 16 + 1...UInt32(i) * 16 + 16).count
        }
        XCTAssertLessThanOrEqual(count, 32 + 60 * 4)
    }
}
