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

    func testAListIsWholeOnlyWithItsLastLine() throws {
        func isWhole(_ reply: String) -> Bool { GuestWindowsTestable.isWholeList(Data(reply.utf8)) }
        XCTAssertTrue(isWhole("140994 2940 20261228 - OneNote\r\nEND\r\n")) // as the helper sends it
        XCTAssertTrue(isWhole("140994 2940 20261228 - OneNote\nEND\n"))
        XCTAssertTrue(isWhole("END\r\n"))
        XCTAssertFalse(isWhole("140994 2940 WEEKEND\r\n"))
        XCTAssertFalse(isWhole("140994 2940 20261228 - OneNote\r\nEND"))
        XCTAssertFalse(isWhole(""))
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

    // two pairs in the same order on both sides, and two windows with one title
    private let macSide = [Mac(wid: 1, title: "Page"), Mac(wid: 3, title: "A"), Mac(wid: 2, title: "Page"), Mac(wid: 4, title: "B")]
    private let guestSide = [Guest(hwnd: 10, pid: 2940, title: "Page"), Guest(hwnd: 30, pid: 2940, title: "A"),
                             Guest(hwnd: 20, pid: 2940, title: "Page"), Guest(hwnd: 40, pid: 2940, title: "B")]

    func testUnknownOnesGoByOrderOfUse() throws {
        XCTAssertEqual(pick(1, macSide, guestSide)?.hwnd, 10)
        XCTAssertEqual(pick(2, macSide, guestSide)?.hwnd, 20)
        XCTAssertEqual(pick(2, macSide, guestSide)?.isCertain, false)
    }

    func testNoGuessWithFewerThanTwoPairsToBearItOut() throws {
        XCTAssertNil(pick(2, Array(macSide.dropLast()), Array(guestSide.dropLast())))
    }

    func testNoGuessWhileOneOfThemIsNew() throws {
        // listed last here, in front there
        let mac = macSide.map { Mac(wid: $0.wid, title: $0.title, isPlacedByUse: $0.wid != 2) }
        XCTAssertNil(pick(2, mac, guestSide))
        XCTAssertNil(pick(1, mac, guestSide))
    }

    func testANewWindowBesideAKnownOneIsCertain() throws {
        XCTAssertEqual(pick(2, [mac(1, "Page"), mac(2, "Page")], [guest(20, "Page"), guest(10, "Page")], known: [1: 10])?.hwnd, 20)
    }

    func testTheOnlyOneLeftWhateverItsTitle() throws {
        // both new, named after the app here; 1 is known, and the other has its page's name there already
        let mac = [mac(1, "OneNote"), mac(2, "OneNote")], guest = [guest(20, "Page"), guest(10, "OneNote")]
        XCTAssertEqual(pick(2, mac, guest, known: [1: 10])?.hwnd, 20)
        XCTAssertEqual(pick(2, mac, guest, known: [1: 10])?.isCertain, false)
        XCTAssertNil(pick(2, mac, guest + [self.guest(30, "Other")], known: [1: 10]))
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
        XCTAssertNil(pick(1, macSide, [guest(50, "Page")] + guestSide))
    }

    func testNoGuessWhenTheOrdersDiffer() throws {
        XCTAssertNil(pick(2, macSide, guestSide.reversed()))
    }

    func testNoGuessOnceTheSwitchMayHaveChangedTheOrder() throws {
        XCTAssertNil(pick(2, macSide, guestSide, byUse: false))
        XCTAssertEqual(pick(2, macSide, guestSide, known: [2: 20], byUse: false)?.hwnd, 20)
    }

    func testAGuessIsNeverKept() throws {
        XCTAssertEqual(pick(1, macSide, guestSide)?.isCertain, false)
        XCTAssertEqual(GuestWindowsTestable.updated([:], GuestWindowsTestable.pairs(macSide, guestSide, known: [:]), macSide, guestSide, existing: []), [3: 30, 4: 40])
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
