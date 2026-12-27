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

    private func filter(_ values: Set<String>, inverted: Bool = false) -> WindowFilter {
        WindowFilter(attribute: "project", values: values, isInverted: inverted)
    }

    func testANameShowsOnlyItsWindowsAndAgainEverything() throws {
        XCTAssertEqual(WindowFilter.only("A", "project", nil), filter(["A"]))
        XCTAssertEqual(WindowFilter.only("B", "project", filter(["A"])), filter(["B"]))
        XCTAssertEqual(WindowFilter.only("A", "project", filter(["A", "B"])), filter(["A"]))
        XCTAssertNil(WindowFilter.only("A", "project", filter(["A"])))
    }

    func testABoxTurnsOneValueOnOrOff() throws {
        let all = ["A", "B", "C", WindowFilter.other]
        let withoutA = WindowFilter.toggling("A", "project", nil, all: all)
        XCTAssertEqual(withoutA, filter(["A"], inverted: true))
        XCTAssertEqual(withoutA?.shows("new"), true, "a value that comes later is on")
        XCTAssertNil(WindowFilter.toggling("A", "project", withoutA, all: all))
        XCTAssertEqual(WindowFilter.toggling("B", "project", filter(["A"]), all: all), filter(["A", "B"]))
        XCTAssertEqual(WindowFilter.toggling("A", "project", filter(["A"]), all: all), filter([]))
        XCTAssertNil(WindowFilter.toggling("C", "project", filter(["A", "B", WindowFilter.other]), all: all), "everything is on again")
    }

    func testAllTurnsEverythingOffThenOn() throws {
        let off = WindowFilter.togglingAll("project", nil)
        XCTAssertEqual(off, filter([]))
        XCTAssertEqual(["A", WindowFilter.other].map { off!.shows($0) }, [false, false])
        XCTAssertNil(WindowFilter.togglingAll("project", off))
        XCTAssertNil(WindowFilter.togglingAll("project", filter(["A"], inverted: true)))
    }

    func testAFilterShowsAWindowByItsFirstValue() throws {
        WindowAttributes.current = WindowAttributes(windows: [10: ["project": ["A", "B"]], 11: ["project": ["B"]], 12: ["machine": ["box"]]])
        defer { WindowAttributes.current = WindowAttributes(); WindowGroups.keep(nil); WindowGroups.set(nil) }
        func admitted() -> [CGWindowID] { [10, 11, 12].filter { WindowGroups.admits($0) } }
        XCTAssertEqual(admitted(), [10, 11, 12])
        XCTAssertFalse(WindowGroups.showsEverySpace)
        WindowGroups.set(filter(["B"]))
        XCTAssertEqual(admitted(), [11], "10 is colored by its first project")
        XCTAssertTrue(WindowGroups.showsEverySpace)
        WindowGroups.set(filter(["B"], inverted: true))
        XCTAssertEqual(admitted(), [10, 12])
        XCTAssertFalse(WindowGroups.showsEverySpace, "leaving some out brings in no other Space")
        WindowGroups.set(filter([WindowFilter.other]))
        XCTAssertEqual(admitted(), [12])
        XCTAssertTrue(WindowGroups.admits(nil))
    }

    /// Resting on a name shows that value, resting on a Desktop everything there; leaving, the filter again.
    func testAPreviewStandsInForTheFilter() throws {
        WindowAttributes.current = WindowAttributes(windows: [10: ["project": ["A"]], 11: ["project": ["B"]]])
        defer { WindowAttributes.current = WindowAttributes(); WindowGroups.set(nil) }
        func admitted() -> [CGWindowID] { [10, 11].filter { WindowGroups.admits($0) } }
        WindowGroups.set(filter(["A"]))
        WindowGroups.preview = .values(filter(["B"]))
        XCTAssertEqual(admitted(), [11])
        XCTAssertTrue(WindowGroups.showsEverySpace)
        WindowGroups.preview = .space(4)
        XCTAssertEqual(admitted(), [10, 11])
        XCTAssertEqual(WindowGroups.previewedSpace, 4)
        XCTAssertFalse(WindowGroups.showsEverySpace)
        XCTAssertNil(WindowGroups.shown("project"), "every eye is open: nothing is left out there")
        WindowGroups.preview = nil
        XCTAssertEqual(admitted(), [10])
        XCTAssertEqual(WindowGroups.shown("project"), filter(["A"]))
    }

    func testAKeptFilterFollowsTheKeyUntilEverythingIsOn() throws {
        defer { WindowGroups.keep(nil); WindowGroups.set(nil) }
        WindowGroups.set(filter(["A"]))
        XCTAssertFalse(WindowGroups.isKept)
        WindowGroups.set(filter(["B"]))
        XCTAssertNil(WindowGroups.kept)
        WindowGroups.keep(WindowGroups.filter)
        XCTAssertTrue(WindowGroups.isKept)
        WindowGroups.set(filter(["A", "B"]))
        XCTAssertEqual(WindowGroups.kept, filter(["A", "B"]))
        WindowGroups.set(nil)
        XCTAssertNil(WindowGroups.kept)
    }

    func testValuesAreCountedInTheOrderTheyWereUsed() throws {
        let other = WindowFilter.other
        let counted = Layout.counted(["B", other, "A", "B", "B", other], last: other)
        XCTAssertEqual(counted.map(\.value), ["B", "A", other])
        XCTAssertEqual(counted.map(\.count), [3, 1, 2])
        XCTAssertEqual(Layout.counted([], last: other).count, 0)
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

    func testNumbersAndDigits() throws {
        let a = WindowAttributes.parse(Data(##"{"numbers": {"project": {"A": 2, "B": 0, "C": "3", "D": 10}, "x": [1]}}"##.utf8))
        XCTAssertEqual(a.numbers, ["project": ["A": 2]])
        XCTAssertEqual(WindowAttributes.merge([a, WindowAttributes(numbers: ["project": ["A": 4, "E": 1]])]).numbers, ["project": ["A": 4, "E": 1]])
        XCTAssertEqual([29, 18, 19, 20, 21, 23, 22, 26, 28, 25].map { SidePaneLayoutTestable.digit($0) }, Array(0...9), "kVK_ANSI_0 to 9")
        XCTAssertEqual([82, 83, 92].map { SidePaneLayoutTestable.digit($0) }, [0, 1, 9], "the keypad")
        XCTAssertNil(SidePaneLayoutTestable.digit(50), "`")
        XCTAssertNil(SidePaneLayoutTestable.digit(24), "=")
    }

    func testGridFillsColumns() throws {
        func grid(_ count: Int, _ width: CGFloat) -> [Int] {
            let g = SidePaneLayoutTestable.grid(count, width: width, minWidth: 190, gap: 6, maxLines: 12)
            return [g.columns, g.lines]
        }
        XCTAssertEqual(grid(13, 386), [2, 7])
        XCTAssertEqual(grid(12, 385), [1, 12])
        XCTAssertEqual(grid(13, 385), [2, 7], "too many for one column: none is left out")
        XCTAssertEqual(grid(1, 800), [1, 1])
        XCTAssertEqual(grid(3, 100), [1, 3], "narrower than one: still one column")
        XCTAssertEqual(grid(12, 600), [3, 4])
    }
}
