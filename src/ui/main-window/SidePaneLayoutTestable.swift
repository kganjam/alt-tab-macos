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

    /// Each value once with its number of windows, in the order given (most recently used first); `last` at the end.
    static func counted(_ values: [String], last: String) -> [(value: String, count: Int)] {
        var counts = [String: Int](), order = [String]()
        for value in values {
            if counts[value] == nil { order.append(value) }
            counts[value, default: 0] += 1
        }
        return (order.filter { $0 != last } + (counts[last] == nil ? [] : [last])).map { ($0, counts[$0]!) }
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
