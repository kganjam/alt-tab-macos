import Foundation

/// The Desktop of a window WindowServer says is on none. macOS takes a minimized window off its Desktop, so AltTab
/// counted it on whichever one was showing: a minimized window followed you to every Desktop.
enum WindowSpaceTestable {
    /// `known`: the Desktops WindowServer last gave for it, [] if never. `siblings`: those of its app's other windows.
    /// `existing`: every Desktop in order. A new window is on none for a moment as well: that one is where you are.
    static func home<ID: Hashable>(known: [ID], isMinimized: Bool, siblings: [[ID]], existing: [ID], visible: [ID]) -> [ID] {
        let kept = known.filter(existing.contains)
        if !kept.isEmpty { return kept }
        guard isMinimized else { return visible }
        // Minimized before AltTab first saw it: where most of the app's windows are, else the first Desktop.
        let counts = siblings.reduce(into: [ID: Int]()) { counts, spaces in
            if spaces.count == 1 { counts[spaces[0], default: 0] += 1 }
        }
        let most = counts.values.max() ?? 0
        return (existing.first { most > 0 && counts[$0] == most } ?? existing.first).map { [$0] } ?? visible
    }
}
