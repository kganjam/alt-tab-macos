import XCTest

final class WindowTokensTests: XCTestCase {
    private struct NoAnswer: Error {}
    private let a = Data([1]), b = Data([2]), c = Data([3])

    func testAskTellsAWindowThatIsGoneFromAnAppThatDoesNotAnswer() throws {
        let result = WindowTokensTestable.ask(["10", "11", "12"], isOutOfTime: { false }) { wid -> String? in
            if wid == "11" { throw NoAnswer() }
            return wid == "12" ? nil : "window \(wid)"
        }
        XCTAssertEqual(result.found, ["window 10"])
        XCTAssertEqual(result.answered, ["10", "12"])
    }

    func testAskStopsOnceOutOfTime() throws {
        var calls = 0
        let result = WindowTokensTestable.ask((0..<58).map { "\($0)" }, isOutOfTime: { calls >= 1 }) { _ -> String? in
            calls += 1
            throw NoAnswer()
        }
        XCTAssertEqual(calls, 1)
        XCTAssertEqual(result.found, [])
        XCTAssertEqual(result.answered, [])
    }

    func testAWindowNotListedYetKeepsItsToken() throws {
        let saved = WindowTokensTestable.toSave(listed: ["1": ["10": a]], unlisted: ["1": ["11": b], "2": ["20": c]], owners: ["11": "1", "20": "2"])
        XCTAssertEqual(saved, ["1": ["10": a, "11": b], "2": ["20": c]])
    }

    func testATokenGoesWithItsWindowOrItsApp() throws {
        // 11 was closed; 20's id now belongs to another app's window
        let saved = WindowTokensTestable.toSave(listed: ["1": ["10": a]], unlisted: ["1": ["11": b], "2": ["20": c]], owners: ["20": "3"])
        XCTAssertEqual(saved, ["1": ["10": a]])
    }

    func testNothingGoesWhenWindowServerDoesNotSay() throws {
        XCTAssertEqual(WindowTokensTestable.toSave(listed: [:], unlisted: ["1": ["11": b]], owners: nil), ["1": ["11": b]])
    }

    func testTheListedWindowsTokenWins() throws {
        XCTAssertEqual(WindowTokensTestable.toSave(listed: ["1": ["10": a]], unlisted: ["1": ["10": b]], owners: ["10": "1"]), ["1": ["10": a]])
    }
}
