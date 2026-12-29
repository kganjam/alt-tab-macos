import XCTest

final class GuestWindowsTests: XCTestCase {
    private typealias Mac = GuestWindowsTestable.MacWindow
    private typealias Guest = GuestWindowsTestable.GuestWindow
    private func mac(_ wid: CGWindowID, _ title: String) -> Mac { Mac(wid: wid, title: title) }
    private func guest(_ hwnd: Int, _ title: String, pid: Int = 2940) -> Guest { Guest(hwnd: hwnd, pid: pid, title: title) }

    private func pick(_ wid: CGWindowID, _ mac: [Mac], _ guest: [Guest], known: [CGWindowID: Int] = [:]) -> (hwnd: Int, isCertain: Bool)? {
        GuestWindowsTestable.pick(wid, mac, guest, GuestWindowsTestable.pairs(mac, guest, known: known))
    }

    func testTitlesCompareWithoutWhatOnlyOneSideHas() throws {
        XCTAssertEqual(GuestWindowsTestable.comparable("20261228 - OneNote\0\0"), "20261228 - OneNote")
        XCTAssertEqual(GuestWindowsTestable.comparable("Staff - Meeting  \0"), "Staff - Meeting")
        XCTAssertEqual(GuestWindowsTestable.comparable("Page - Microsoft\u{200B} Edge"), "Page - Microsoft Edge")
        XCTAssertEqual(GuestWindowsTestable.comparable("a\r\nb"), "a b")
    }

    func testParseKeepsOrderAndSpacesAndSkipsWhatIsNoWindow() throws {
        XCTAssertEqual(GuestWindowsTestable.parse("140994 2940 20261228 - OneNote\r\n60 5568 END of day\r\nEND"),
                       [guest(140994, "20261228 - OneNote"), guest(60, "END of day", pid: 5568)])
    }

    func testAnEarlierPairDecidesWhateverIsInFront() throws {
        let mac = [mac(1, "Page"), mac(2, "Page")], guest = [guest(10, "Page"), guest(20, "Page")]
        let result = pick(1, mac, guest, known: [1: 20])
        XCTAssertEqual(result?.hwnd, 20)
        XCTAssertEqual(result?.isCertain, true)
    }

    func testTheOneLeftOverIsCertain() throws {
        let mac = [mac(1, "Page"), mac(2, "Page"), mac(3, "Other")], guest = [guest(10, "Page"), guest(20, "Page"), guest(30, "Other")]
        XCTAssertEqual(GuestWindowsTestable.pairs(mac, guest, known: [1: 10]), [1: 10, 2: 20, 3: 30])
    }

    func testUnknownOnesGoByOrderOfUse() throws {
        let mac = [mac(1, "Page"), mac(3, "Other"), mac(2, "Page")], guest = [guest(10, "Page"), guest(30, "Other"), guest(20, "Page")]
        XCTAssertEqual(pick(1, mac, guest)?.hwnd, 10)
        XCTAssertEqual(pick(2, mac, guest)?.hwnd, 20)
        XCTAssertEqual(pick(2, mac, guest)?.isCertain, false)
    }

    func testAnEarlierPairEndsWhenTheTitlesDiffer() throws {
        // 1 went on to another page since: 10 is not it for "Page"
        XCTAssertEqual(GuestWindowsTestable.pairs([mac(1, "New")], [guest(10, "Page"), guest(20, "New")], known: [1: 10]), [1: 20])
    }

    func testAnotherProgramsWindowOfTheSameTitleIsNotTaken() throws {
        let mac = [mac(1, "Page"), mac(2, "Other")], guest = [guest(99, "Page", pid: 7), guest(10, "Page"), guest(20, "Other")]
        XCTAssertEqual(pick(1, mac, guest)?.hwnd, 10)
        XCTAssertEqual(pick(1, mac, guest)?.isCertain, true)
    }

    func testATitleTwoProgramsHaveIsNotCertainWhenNothingElseTellsThemApart() throws {
        let guest = [guest(10, "Page", pid: 8), guest(99, "Page", pid: 7), guest(98, "Page", pid: 7)]
        XCTAssertEqual(GuestWindowsTestable.pairs([mac(1, "Page")], guest, known: [:]), [:])
        XCTAssertEqual(pick(1, [mac(1, "Page")], guest)?.hwnd, 10) // the front one, as by title
        XCTAssertEqual(pick(1, [mac(1, "Page")], guest)?.isCertain, false)
    }

    func testNoWindowOfThatTitle() throws {
        XCTAssertNil(pick(1, [mac(1, "OneNote"), mac(2, "Page")], [guest(20, "Page"), guest(10, "Page")]))
        XCTAssertNil(pick(1, [mac(1, "Page")], []))
    }

    func testFewerInWindowsThanOnTheMac() throws {
        XCTAssertEqual(pick(2, [mac(1, "Page"), mac(2, "Page")], [guest(10, "Page")])?.hwnd, 10)
    }
}
