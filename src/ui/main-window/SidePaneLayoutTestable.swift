import Foundation

/// The side pane's arithmetic, without views: how its parts share the height, and which windows of the other
/// Desktops it lists.
enum SidePaneLayoutTestable {
    struct Section: Equatable {
        let space: UInt64
        /// Indexes into the windows given, the most recently used first.
        var windows: [Int]
    }

    /// The windows on the Desktops not shown, one section per Desktop in the order of `spaces`: each Desktop's most
    /// recently used window, then the most recently used of all, at most `perSpace` of one Desktop and `rows` lines in
    /// all with the headings. `windows` come most recently used first, each with the Desktop it is on.
    static func sections(_ windows: [UInt64?], spaces: [UInt64], perSpace: Int, rows: Int) -> [Section] {
        let known = Set(spaces)
        var picked = [UInt64: [Int]](), left = rows
        let firsts = spaces.compactMap { space in windows.firstIndex { $0 == space } }.sorted()
        for i in firsts where left >= 2 {
            picked[windows[i]!] = [i]
            left -= 2
        }
        for (i, space) in windows.enumerated() where left > 0 {
            guard let space, known.contains(space), let its = picked[space], its.count < perSpace, !its.contains(i) else { continue }
            picked[space]!.append(i)
            left -= 1
        }
        return spaces.compactMap { space in picked[space].map { Section(space: space, windows: $0) } }
    }

    /// The height of the other Desktops' part: what it needs while the titles fit too, else at most 2/5 of what is
    /// left under the key, more when the titles need less.
    static func otherSpacesHeight(available: CGFloat, titles: CGFloat, needed: CGFloat) -> CGFloat {
        min(needed, max(available * 0.4, available - titles)).rounded(.down)
    }

    /// The digit of a key, by its place: the row above the letters or the keypad, whatever the layout writes there.
    static func digit(_ keyCode: UInt32) -> Int? {
        [[29, 18, 19, 20, 21, 23, 22, 26, 28, 25], [82, 83, 84, 85, 86, 87, 88, 89, 91, 92]].compactMap { $0.firstIndex(of: Int(keyCode)) }.first
    }

    /// Each value once with its number of windows, in the order given (most recently used first); `last` at the end.
    static func counted(_ values: [String], last: String) -> [(value: String, count: Int)] {
        var counts = [String: Int](), order = [String]()
        for value in values {
            if counts[value] == nil { order.append(value) }
            counts[value, default: 0] += 1
        }
        return (order.filter { $0 != last } + (counts[last] == nil ? [] : [last])).map { ($0, counts[$0]!) }
    }

    /// `count` rows of the same width in as many columns as fit, filled down each column: how many, and how long. More
    /// columns than fit well rather than more than `maxLines`: names are cut then, but none is missing.
    static func grid(_ count: Int, width: CGFloat, minWidth: CGFloat, gap: CGFloat, maxLines: Int) -> (columns: Int, lines: Int) {
        let columns = max(1, min(count, Int((width + gap) / (minWidth + gap))), (count + maxLines - 1) / maxLines)
        return (columns, max(1, (count + columns - 1) / columns))
    }

    /// Chips of these widths in lines of `width`: each one's x and line. One wider than the line gets a line of its own.
    static func flow(_ widths: [CGFloat], width: CGFloat, gap: CGFloat) -> [(x: CGFloat, line: Int)] {
        var x = CGFloat(0), line = 0
        return widths.map { w in
            if x > 0 && x + w > width { (x, line) = (0, line + 1) }
            defer { x += w + gap }
            return (x, line)
        }
    }
}
