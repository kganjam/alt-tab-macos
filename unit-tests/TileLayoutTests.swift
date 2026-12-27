import XCTest

final class TileLayoutTests: XCTestCase {
    private let height = CGFloat(50)
    private let padding = CGFloat(10)

    private func packedHeight(_ widths: [CGFloat?], _ widthMax: CGFloat, leftToRight: Bool = true) -> CGFloat {
        TileLayoutTestable.packedHeight(widths, tileHeight: height, padding: padding, widthMax: widthMax, leftToRight: leftToRight)
    }

    func testTilesThatFitStayOnOneRow() throws {
        // x: 10 → 120 → 230 → 340 ≤ 400
        XCTAssertEqual(packedHeight([100, 100, 100], 400), 70)
    }

    func testOverflowingTileStartsANewRow() throws {
        // the 4th tile would end at 450 > 400
        XCTAssertEqual(packedHeight([100, 100, 100, 100], 400), 130)
        XCTAssertEqual(packedHeight([100, 100, 100, 100, 100, 100, 100], 400), 190)
    }

    func testTilesNotDisplayedTakeNoSpace() throws {
        XCTAssertEqual(packedHeight([100, nil, 100, nil, 100, 100, nil], 400), packedHeight([100, 100, 100, 100], 400))
    }

    func testNoTileIsOneEmptyRow() throws {
        XCTAssertEqual(packedHeight([], 400), 70)
        XCTAssertEqual(packedHeight([nil, nil], 400), 70)
    }

    func testRightToLeftPacksLikeLeftToRight() throws {
        let widths: [CGFloat?] = [120, 300, 80, nil, 250, 250, 90, 410, 60, 60, 60, 200]
        for widthMax in stride(from: CGFloat(300), through: 1200, by: 37) {
            XCTAssertEqual(packedHeight(widths, widthMax, leftToRight: false), packedHeight(widths, widthMax), "widthMax=\(widthMax)")
        }
    }

    func testNarrowerGridIsNeverShorter() throws {
        let widths: [CGFloat?] = (0..<190).map(varied)
        var previous = CGFloat.greatestFiniteMagnitude
        for widthMax in stride(from: CGFloat(400), through: 3000, by: 50) {
            let height = packedHeight(widths, widthMax)
            XCTAssertLessThanOrEqual(height, previous, "widthMax=\(widthMax)")
            previous = height
        }
    }

    private func varied(_ index: Int) -> CGFloat? {
        guard index % 7 != 0 else { return nil }
        let extra: Int = (index * 37) % 220
        return CGFloat(80 + extra)
    }

    func testTitlesPaneTakesFreeScreenWidthBeforeGridWidth() throws {
        // built-in display: 0.9 of the screen is already used, so the grid gives up most of the pane's width
        XCTAssertEqual(TileLayoutTestable.gridWidth(1794, panelWidthMax: 1938, sideWidth: 536), 1402)
        // wide display: the panel has room to grow, so the grid keeps its width
        XCTAssertEqual(TileLayoutTestable.gridWidth(1700, panelWidthMax: 3700, sideWidth: 536), 1700)
        XCTAssertEqual(TileLayoutTestable.gridWidth(1794, panelWidthMax: 1700, sideWidth: 0), 1794, "no pane: unchanged")
    }

    func testVisibleRowsIncludePartlyVisibleOnes() throws {
        XCTAssertEqual(TileLayoutTestable.visibleRows(0, 100, 24, 350), 0..<5)
        XCTAssertEqual(TileLayoutTestable.visibleRows(36, 100, 24, 350), 1..<6)
        XCTAssertEqual(TileLayoutTestable.visibleRows(8300, 100, 24, 350), 345..<350)
    }

    func testVisibleRowsStayInTheList() throws {
        XCTAssertEqual(TileLayoutTestable.visibleRows(0, 100, 24, 2), 0..<2)
        XCTAssertEqual(TileLayoutTestable.visibleRows(0, 100, 24, 0), 0..<0)
        // the list got shorter (search) while scrolled to its end
        XCTAssertEqual(TileLayoutTestable.visibleRows(8300, 100, 24, 10), 10..<10)
        XCTAssertEqual(TileLayoutTestable.visibleRows(-10, 100, 24, 10), 0..<4)
    }

    /// The pane has one more row than fits its height; two windows in view must never share one.
    func testVisibleRowsFitTheRecycledRows() throws {
        for height in stride(from: CGFloat(24), through: 1100, by: 7) {
            let rows = Int((height / 24).rounded(.up)) + 1
            for y in stride(from: CGFloat(0), through: 500, by: 5) {
                XCTAssertLessThanOrEqual(TileLayoutTestable.visibleRows(y, height, 24, 350).count, rows, "y=\(y) height=\(height)")
            }
        }
    }

    func testTileWidthAddsInsetsAndKeepsTheMinimum() throws {
        XCTAssertEqual(TileLayoutTestable.tileWidth(contentWidth: 200.4, edgeInsets: 5, widthMin: 100), 210)
        XCTAssertEqual(TileLayoutTestable.tileWidth(contentWidth: 10, edgeInsets: 5, widthMin: 100.6), 101)
    }
}
