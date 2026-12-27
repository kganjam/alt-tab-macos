import XCTest

final class WindowSpaceTests: XCTestCase {
    private func home(_ known: [Int] = [], minimized: Bool = true, _ siblings: [[Int]] = [], visible: Int = 4) -> [Int] {
        WindowSpaceTestable.home(known: known, isMinimized: minimized, siblings: siblings, existing: [1, 4, 1903], visible: [visible])
    }

    /// Minimized on Desktop 1, then Desktops 4 and 1903 show: it stays Desktop 1's.
    func testAMinimizedWindowStaysOnItsDesktop() {
        XCTAssertEqual(home([1]), [1])
        XCTAssertEqual(home([1], visible: 1903), [1])
    }

    /// AltTab started after it was minimized: with most of its app's windows, whichever Desktop shows.
    func testAMinimizedWindowNeverSeenElsewhere() {
        XCTAssertEqual(home([], [[1903], [1903], [1]]), [1903])
        XCTAssertEqual(home([], [[1903], [1903], [1]], visible: 1), [1903])
        XCTAssertEqual(home([], [[4], [1]]), [1], "a tie: the first of them")
        XCTAssertEqual(home([], [[1, 4, 1903]]), [1], "a window on every Desktop says nothing")
        XCTAssertEqual(home(), [1])
    }

    func testADesktopRemovedAndANewWindow() {
        XCTAssertEqual(home([77], [[4]]), [4])
        XCTAssertEqual(home([], minimized: false, [[1]]), [4], "a new window is where you are until WindowServer says")
        XCTAssertEqual(home([1], minimized: false), [1])
    }
}
