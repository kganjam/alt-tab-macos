import Foundation

/// The parts of `WindowTokens` that need neither an app nor WindowServer.
enum WindowTokensTestable {
    /// By pid, by window id. A pid used again by another app is harmless: a token only counts if it gives its window.
    typealias Table = [String: [String: Data]]

    /// Asks for each window in turn. An app that hangs takes a second to fail each call, so the ones left once
    /// `isOutOfTime` wait for the next attempt. `answered` has the ones it gave no window for, not the ones that threw.
    static func ask<Window>(_ wids: [String], isOutOfTime: () -> Bool, window: (String) throws -> Window?) -> (found: [Window], answered: [String]) {
        var found = [Window](), answered = [String]()
        for wid in wids {
            guard !isOutOfTime() else { break }
            do {
                if let window = try window(wid) { found.append(window) }
                answered.append(wid)
            } catch {}
        }
        return (found, answered)
    }

    /// What to write: the tokens of the windows AltTab lists, and those from before the restart whose window it has not
    /// listed since but WindowServer still has. `owners`: the pid of each of the latter; nil if WindowServer did not say.
    static func toSave(listed: Table, unlisted: Table, owners: [String: String]?) -> Table {
        unlisted.reduce(into: listed) { table, app in
            let kept = app.value.filter { wid, _ in owners.map { $0[wid] == app.key } ?? true }
            guard !kept.isEmpty else { return }
            table[app.key, default: [:]].merge(kept) { listed, _ in listed }
        }
    }
}
