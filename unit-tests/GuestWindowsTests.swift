import XCTest

final class GuestWindowsTests: XCTestCase {
    private typealias Mac = GuestWindowsTestable.MacWindow
    private typealias Guest = GuestWindowsTestable.GuestWindow
    private func mac(_ wid: CGWindowID, _ title: String) -> Mac { Mac(wid: wid, title: title) }
    private func guest(_ hwnd: Int, _ title: String, pid: Int = 2940) -> Guest { Guest(hwnd: hwnd, pid: pid, title: title) }

    private func pick(_ wid: CGWindowID, _ mac: [Mac], _ guest: [Guest], known: [CGWindowID: Int] = [:], byUse: Bool = true) -> (hwnd: Int, isCertain: Bool)? {
        GuestWindowsTestable.pick(wid, mac, guest, GuestWindowsTestable.pairs(mac, guest, known: known), byUse: byUse)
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
        XCTAssertNil(pick(1, [mac(1, "Page")], guest)) // by title: the front one
    }

    func testNoWindowOfThatTitle() throws {
        XCTAssertNil(pick(1, [mac(1, "OneNote"), mac(2, "Page")], [guest(20, "Page"), guest(10, "Page")]))
        XCTAssertNil(pick(1, [mac(1, "Page")], []))
    }

    func testNoGuessWhenOneSideHasMoreOfThem() throws {
        XCTAssertNil(pick(2, [mac(1, "Page"), mac(2, "Page")], [guest(10, "Page")]))
        XCTAssertNil(pick(1, [mac(1, "Page"), mac(2, "Page")], [guest(30, "Page"), guest(10, "Page"), guest(20, "Page")]))
    }

    func testNoGuessWhenTheOrdersDiffer() throws {
        let mac = [mac(1, "A"), mac(2, "B"), mac(3, "Page"), mac(4, "Page")]
        XCTAssertNil(pick(4, mac, [guest(20, "B"), guest(10, "A"), guest(40, "Page"), guest(30, "Page")]))
        XCTAssertEqual(pick(4, mac, [guest(10, "A"), guest(20, "B"), guest(30, "Page"), guest(40, "Page")])?.hwnd, 40)
    }

    func testNoGuessOnceTheSwitchMayHaveChangedTheOrder() throws {
        let mac = [mac(1, "Page"), mac(2, "Page")], guest = [guest(20, "Page"), guest(10, "Page")]
        XCTAssertNil(pick(2, mac, guest, byUse: false))
        XCTAssertEqual(pick(2, mac, guest, known: [2: 20], byUse: false)?.hwnd, 20)
    }

    func testAGuessIsNeverKept() throws {
        let mac = [mac(1, "Page"), mac(2, "Page")], guest = [guest(10, "Page"), guest(20, "Page")]
        XCTAssertEqual(pick(1, mac, guest)?.isCertain, false)
        XCTAssertEqual(GuestWindowsTestable.updated([:], GuestWindowsTestable.pairs(mac, guest, known: [:]), mac, guest, existing: []), [:])
    }

    func testAWrongPairIsPutRightWhileTheTitlesDiffer() throws {
        let mac = [mac(1, "New"), mac(2, "Page")], guest = [guest(10, "New"), guest(20, "Page")], wrong: [CGWindowID: Int] = [1: 20, 2: 10]
        let pairs = GuestWindowsTestable.pairs(mac, guest, known: wrong)
        XCTAssertEqual(GuestWindowsTestable.updated(wrong, pairs, mac, guest, existing: [1, 2]), [1: 10, 2: 20])
    }

    func testAPairEndsWithEitherWindow() throws {
        let known: [CGWindowID: Int] = [1: 10, 2: 20, 3: 30], mac = [mac(1, "Page"), mac(2, "Page")], guest = [guest(10, "Page"), guest(40, "Page")]
        XCTAssertEqual(GuestWindowsTestable.updated(known, [1: 10], mac, guest, existing: [1, 2, 3]), [1: 10, 3: 30]) // 3 is another app's
        XCTAssertEqual(GuestWindowsTestable.updated(known, [1: 10], mac, guest, existing: [1, 2]), [1: 10])
        XCTAssertEqual(GuestWindowsTestable.updated(known, [1: 10], mac, guest, existing: nil), [1: 10, 3: 30])
    }
}
