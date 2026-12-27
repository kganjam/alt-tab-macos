import XCTest

final class SidePaneTests: XCTestCase {
    private typealias Layout = SidePaneLayoutTestable

    func testAttributesReadColorsAndSpaces() throws {
        let json = ##"{"windows": {"10": {"project": ["A", "B"]}}, "colors": {"project": {"A": "#ff9f0a", "C": 3}, "x": 1},"##
            + ##" "spaces": {"4": {"number": 2, "name": "A", "color": "#ff9f0a"}, "1": {"number": 1, "name": "Main"}, "y": {}, "9": {"name": "no number"}}}"##
        let a = WindowAttributes.parse(json.data(using: .utf8)!)
        XCTAssertEqual(a.value("project", 10), "A")
        XCTAssertNil(a.value("project", 11))
        XCTAssertNil(a.value("project", nil))
        XCTAssertEqual(a.colors, ["project": ["A": "#ff9f0a"]])
        XCTAssertEqual(a.spaces, [4: .init(number: 2, name: "A", color: "#ff9f0a"), 1: .init(number: 1, name: "Main", color: nil)])
        XCTAssertEqual(WindowAttributes.parse("no".data(using: .utf8)!), WindowAttributes())
        let b = WindowAttributes(colors: ["project": ["A": "#000000", "D": "#ffffff"]], spaces: [4: .init(number: 3, name: "D", color: nil)])
        let merged = WindowAttributes.merge([a, b])
        XCTAssertEqual(merged.colors["project"], ["A": "#000000", "D": "#ffffff"])
        XCTAssertEqual(merged.spaces[4]?.name, "D")
        XCTAssertEqual(merged.windows, a.windows)
    }

    func testTogglingAValueShowsTheWindowsOfThatColorThenAll() throws {
        WindowAttributes.current = WindowAttributes(windows: [10: ["project": ["A", "B"]], 11: ["project": ["B"]], 12: ["machine": ["box"]]])
        defer { WindowAttributes.current = WindowAttributes(); WindowGroups.showAll() }
        XCTAssertTrue(WindowGroups.admits(12))
        WindowGroups.toggle("project", "B")
        XCTAssertEqual(WindowGroups.narrowed(to: "project"), "B")
        XCTAssertEqual([10, 11, 12].map { WindowGroups.admits($0) }, [false, true, false], "10 is colored by its first project")
        WindowGroups.toggle("project", "A")
        XCTAssertEqual([10, 11, 12].map { WindowGroups.admits($0) }, [true, false, false])
        XCTAssertFalse(WindowGroups.admits(nil))
        WindowGroups.toggle("project", "A")
        XCTAssertNil(WindowGroups.narrowed(to: "project"))
        XCTAssertTrue(WindowGroups.admits(12) && WindowGroups.admits(nil))
    }

    func testRgb() throws {
        let c = try XCTUnwrap(WindowAttributes.rgb("#ff8000"))
        XCTAssertEqual(c.0, 1)
        XCTAssertEqual(c.1, 128 / 255, accuracy: 0.001)
        XCTAssertEqual(c.2, 0)
        for bad in ["", "ff8000", "#ff80", "#gg8000"] { XCTAssertNil(WindowAttributes.rgb(bad), bad) }
    }

    func testSectionsKeepTheDesktopsOrderAndTheMostRecentWindows() throws {
        // by recency; 4 is shown (not in spaces), nil: on none
        let windows: [UInt64?] = [9, 1, 9, 4, 9, nil, 1, 9, 1]
        XCTAssertEqual(Layout.sections(windows, spaces: [1, 9], perSpace: 5, rows: 20), [.init(space: 1, windows: [1, 6, 8]), .init(space: 9, windows: [0, 2, 4, 7])])
        XCTAssertEqual(Layout.sections(windows, spaces: [1, 9], perSpace: 2, rows: 20), [.init(space: 1, windows: [1, 6]), .init(space: 9, windows: [0, 2])])
        XCTAssertEqual(Layout.sections(windows, spaces: [1, 9], perSpace: 5, rows: 6), [.init(space: 1, windows: [1]), .init(space: 9, windows: [0, 2, 4])], "two headings and four windows")
        XCTAssertEqual(Layout.sections(windows, spaces: [1, 9, 12], perSpace: 5, rows: 3), [.init(space: 9, windows: [0, 2])], "no room for the second: the more recent stays")
        XCTAssertEqual(Layout.sections(windows, spaces: [12], perSpace: 5, rows: 9), [], "a Desktop with no window has no heading")
        XCTAssertEqual(Layout.sections(windows, spaces: [1, 9], perSpace: 5, rows: 0), [])
    }

    func testOtherSpacesShareTheHeight() throws {
        XCTAssertEqual(Layout.otherSpacesHeight(available: 1000, titles: 300, needed: 240), 240, "both fit")
        XCTAssertEqual(Layout.otherSpacesHeight(available: 1000, titles: 8000, needed: 240), 240)
        XCTAssertEqual(Layout.otherSpacesHeight(available: 500, titles: 8000, needed: 360), 200, "a long list leaves 2/5")
        XCTAssertEqual(Layout.otherSpacesHeight(available: 500, titles: 100, needed: 480), 400, "a short one leaves the rest")
    }

    func testChipsFlow() throws {
        let at = Layout.flow([50, 40, 30, 300, 20], width: 110, gap: 10)
        XCTAssertEqual(at.map(\.x), [0, 60, 0, 0, 0])
        XCTAssertEqual(at.map(\.line), [0, 0, 1, 2, 3])
    }
}
