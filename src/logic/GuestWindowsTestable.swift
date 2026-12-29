import Cocoa

/// Which window in Windows (HWND) is which Mac window of a Parallels app. All both sides know of a window is its title,
/// and several can have the same one: a new OneNote window opens on the page of the one it came from.
enum GuestWindowsTestable {
    struct MacWindow: Equatable {
        let wid: CGWindowID
        let title: String
        var isPlacedByUse = true
    }

    struct GuestWindow: Equatable {
        let hwnd: Int
        let pid: Int
        let title: String
    }

    /// As it can be compared: Parallels ends titles with NULs, and either side may have invisible characters.
    static func comparable(_ title: String) -> String {
        String(String.UnicodeScalarView(title.unicodeScalars.filter { $0 != "\0" && $0.properties.generalCategory != .format }))
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// The helper's reply to LIST ends with END as a line of its own. In bytes: the lines end with CRLF, which is one
    /// Character in Swift, so that a String with it does not contain "\nEND" (no list ever came through, 2026-12-28).
    static func isWholeList(_ reply: Data) -> Bool {
        ["END\n", "END\r\n"].contains { end in
            let end = Data(end.utf8)
            return reply == end || reply.suffix(end.count + 1) == Data([0x0A]) + end
        }
    }

    /// The helper's reply to LIST: "<hwnd> <pid> <title>" per line, the front window first, then END.
    static func parse(_ reply: String) -> [GuestWindow] {
        reply.split(whereSeparator: \.isNewline).compactMap { line in
            let parts = line.split(separator: " ", maxSplits: 2)
            guard parts.count == 3, let hwnd = Int(parts[0]), let pid = Int(parts[1]) else { return nil }
            return GuestWindow(hwnd: hwnd, pid: pid, title: comparable(String(parts[2])))
        }
    }

    /// The pairs that are certain. `mac`: all windows of one app. `known`: earlier pairs, which count while both sides
    /// still have the same title. Then a title only one window on each side is left with.
    static func pairs(_ mac: [MacWindow], _ guest: [GuestWindow], known: [CGWindowID: Int]) -> [CGWindowID: Int] {
        let own = ownWindows(mac, guest)
        var pairs = [CGWindowID: Int]()
        for window in mac {
            guard let hwnd = known[window.wid], own.contains(where: { $0.hwnd == hwnd && $0.title == window.title }) else { continue }
            pairs[window.wid] = hwnd
        }
        for title in Set(mac.map(\.title)) {
            let left = unpaired(title, mac, own, pairs)
            if left.mac.count == 1, left.guest.count == 1 { pairs[left.mac[0].wid] = left.guest[0].hwnd }
        }
        return pairs
    }

    /// The target's HWND; nil if it cannot be told, and the helper is better asked by title. `mac`: most recently used
    /// first, as before the switch. `byUse`: `guest` is from before the switch as well.
    static func pick(_ wid: CGWindowID, _ mac: [MacWindow], _ guest: [GuestWindow], _ pairs: [CGWindowID: Int], byUse: Bool) -> (hwnd: Int, isCertain: Bool)? {
        if let hwnd = pairs[wid] { return (hwnd, true) }
        guard let title = mac.first(where: { $0.wid == wid })?.title else { return nil }
        let own = ownWindows(mac, guest), left = unpaired(title, mac, own, pairs)
        guard !left.guest.isEmpty else {
            // A new one, still named after its app here and already after its page there: the only one left on each side.
            let taken = Set(pairs.values), others = own.filter { !taken.contains($0.hwnd) }
            return others.count == 1 && mac.count == pairs.count + 1 ? (others[0].hwnd, false) : nil
        }
        guard byUse, left.mac.count == left.guest.count, isInOrderOfUse(mac, guest, pairs), left.mac.allSatisfy(\.isPlacedByUse),
              let rank = left.mac.firstIndex(where: { $0.wid == wid }) else { return nil }
        return (left.guest[rank].hwnd, false)
    }

    /// Windows orders its windows by use too, so the nth used of some is the nth from the front, if two pairs or more bear
    /// it out. Those never used since they opened are not (Outlook, 2026-12-28: 329 of 465 the other way round), nor is a
    /// new one, which is in front there and last here.
    private static func isInOrderOfUse(_ mac: [MacWindow], _ guest: [GuestWindow], _ pairs: [CGWindowID: Int]) -> Bool {
        let places = mac.compactMap { window in pairs[window.wid].flatMap { hwnd in guest.firstIndex { $0.hwnd == hwnd } } }
        return places.count > 1 && places == places.sorted()
    }

    /// What is known after a list. A pair ends with either of its windows, or when its HWND turns out to be another's.
    /// `existing`: those of the known ids WindowServer still has; nil if it did not say.
    static func updated(_ known: [CGWindowID: Int], _ pairs: [CGWindowID: Int], _ mac: [MacWindow], _ guest: [GuestWindow], existing: Set<CGWindowID>?) -> [CGWindowID: Int] {
        let taken = Set(pairs.values), listed = Set(guest.map(\.hwnd)), own = Set(mac.map(\.wid))
        return known.filter { wid, hwnd in
            existing?.contains(wid) ?? true && !taken.contains(hwnd) && (listed.contains(hwnd) || !own.contains(wid))
        }.merging(pairs) { _, new in new }
    }

    private static func unpaired(_ title: String, _ mac: [MacWindow], _ own: [GuestWindow], _ pairs: [CGWindowID: Int]) -> (mac: [MacWindow], guest: [GuestWindow]) {
        let taken = Set(pairs.values)
        return (mac.filter { $0.title == title && pairs[$0.wid] == nil }, own.filter { $0.title == title && !taken.contains($0.hwnd) })
    }

    /// Those of the app's own process, the one with most of its titles: another program's window can have one of them.
    /// Those of each such process if it is a draw, so that a title in two of them is not taken for certain.
    private static func ownWindows(_ mac: [MacWindow], _ guest: [GuestWindow]) -> [GuestWindow] {
        let titles = Set(mac.map(\.title))
        let found = guest.reduce(into: [Int: Set<String>]()) { found, window in
            if titles.contains(window.title) { found[window.pid, default: []].insert(window.title) }
        }
        let most = found.values.map(\.count).max()
        return guest.filter { found[$0.pid]?.count == most }
    }
}
