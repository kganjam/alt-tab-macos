import Cocoa

/// Window groups: a shortcut whose `windowGroupAttribute<N>` names an attribute shows only the windows
/// that share that attribute's value with the window in front when the shortcut was pressed (e.g. the
/// terminal windows on the same machine). AltTab derives no attribute itself: other tools write them
/// to the JSON files listed in `windowAttributesFiles`, in this shape:
///
///     {"windows": {"<window id>": {"machine": "box-1", "project": ["A", "B"]}}}
///
/// A value is a string or a list of strings; a window is in a group when any of its values is the
/// group's, and the front window's group is its first value. A window without the attribute is in no
/// group. When the front window has none, the shortcut is not grouped and shows what its other
/// settings say (e.g. the active app's windows).
///
/// The files may also say how to draw a value and what the macOS Desktops are for (`WindowAttributes`):
///
///     {"colors": {"project": {"A": "#ff9f0a"}}, "spaces": {"4": {"number": 2, "name": "A", "color": "#ff9f0a"}}}
struct WindowGroup: Equatable {
    let attribute: String
    let value: String
    let members: Set<CGWindowID>
}

/// Which values of an attribute are on. A window counts with its first value, the one it is colored by, and as
/// `other` when it has none.
struct WindowFilter: Equatable {
    static let other = ""

    let attribute: String
    /// The values that are on, or when `isInverted`, those that are off.
    var values: Set<String>
    var isInverted: Bool

    func shows(_ value: String) -> Bool { values.contains(value) != isInverted }

    /// `value` alone, or everything again when it is alone already.
    static func only(_ value: String, _ attribute: String, _ now: WindowFilter?) -> WindowFilter? {
        let alone = WindowFilter(attribute: attribute, values: [value], isInverted: false)
        return now == alone ? nil : alone
    }

    /// `value` on or off, the others as they are. `all`: the values there are now; with all of them on, no filter.
    static func toggling(_ value: String, _ attribute: String, _ now: WindowFilter?, all: [String]) -> WindowFilter? {
        var filter = now ?? WindowFilter(attribute: attribute, values: [], isInverted: true)
        filter.values.formSymmetricDifference([value])
        return Set(all + [value]).allSatisfy(filter.shows) ? nil : filter
    }

    /// Everything on, or everything off when it is on.
    static func togglingAll(_ attribute: String, _ now: WindowFilter?) -> WindowFilter? {
        now == nil ? WindowFilter(attribute: attribute, values: [], isInverted: false) : nil
    }
}

enum WindowGroups {
    /// What the pointer rests on in the side pane.
    enum Preview: Equatable {
        case values(WindowFilter)
        /// A Desktop, by its space id: every window on it, whatever the filter.
        case space(UInt64)
    }

    /// Window id -> attribute -> values.
    typealias Table = [CGWindowID: [String: [String]]]

    /// The group of the session in progress, set when a session starts (`begin`); nil when the
    /// shortcut is not grouped.
    private(set) static var current: WindowGroup?
    /// What the user turned on or off in the side pane's key, or asked for through the API; nil: everything is on.
    private(set) static var filter: WindowFilter?
    /// The filter that sessions start with, until everything is on again; nil when a filter lasts for one session.
    private(set) static var kept: WindowFilter?
    /// While the pointer rests on a name of the key or on a Desktop: what a click there would show. Not a choice yet.
    static var preview: Preview?
    static var effective: WindowFilter? {
        switch preview {
        case .values(let previewed): return previewed
        case .space: return nil
        case nil: return filter
        }
    }
    static var previewedSpace: UInt64? {
        if case .space(let id) = preview { return id }
        return nil
    }

    /// Main thread, when a session starts: the group of `sourceWid` (the window in front) for the
    /// shortcut's attribute, if it has one.
    static func begin(_ shortcutIndex: Int, _ sourceWid: CGWindowID?) {
        let attribute = RuntimeFlags.windowGroupAttribute(shortcutIndex)
        filter = nil
        preview = nil
        WindowAttributes.refresh()
        guard !attribute.isEmpty else {
            current = nil
            // a shortcut with a group of its own says what it shows; the others start with what was kept
            filter = kept
            return
        }
        current = group(attribute, anchor: sourceWid, in: AttributeFiles.table())
        Diagnostics.log("GROUP", current.map { "shortcut \(shortcutIndex + 1): \(attribute)=\($0.value), \($0.members.count) windows" }
            ?? "shortcut \(shortcutIndex + 1): window #\(sourceWid ?? 0) has no \(attribute); not grouped")
    }

    /// Whether `window` is shown by the session's group and filter (always, when it has neither).
    static func admits(_ wid: CGWindowID?) -> Bool {
        if previewedSpace != nil { return true }
        if let current, !(wid.map(current.members.contains) ?? false) { return false }
        guard let filter = effective else { return true }
        return filter.shows(WindowAttributes.current.value(filter.attribute, wid) ?? WindowFilter.other)
    }

    /// A filter that picks values shows their windows on every Space: a project is a project wherever its windows are.
    /// One that only leaves some out stays on the Spaces the shortcut shows.
    static var showsEverySpace: Bool { effective.map { !$0.isInverted } ?? false }

    static var isKept: Bool { filter != nil && filter == kept }

    /// What the side pane's key shows of `attribute`: the filter, or the shortcut's group when it is by that attribute.
    static func shown(_ attribute: String) -> WindowFilter? {
        if effective != nil || previewedSpace != nil { return effective }
        return current.flatMap { $0.attribute == attribute ? WindowFilter(attribute: attribute, values: [$0.value], isInverted: false) : nil }
    }

    /// Main thread: the session shows this from now on; nil is everything. A kept filter changes with it.
    static func set(_ newFilter: WindowFilter?) {
        let wasKept = isKept
        // a shortcut's group by the same attribute is what is being changed; everything is everything
        if newFilter == nil || current?.attribute == newFilter?.attribute { current = nil }
        preview = nil
        filter = newFilter
        if wasKept { kept = newFilter }
    }

    /// Keeps this filter from now on, or none.
    static func keep(_ newFilter: WindowFilter?) {
        kept = newFilter
    }

    /// The kept filter has nothing to show: this session shows every window.
    static func skipFilter() {
        filter = nil
    }

    static func group(_ attribute: String, anchor wid: CGWindowID?, in table: Table) -> WindowGroup? {
        guard !attribute.isEmpty, let wid, let value = table[wid]?[attribute]?.first else { return nil }
        let members = Set(table.compactMap { $0.value[attribute]?.contains(value) == true ? $0.key : nil })
        return WindowGroup(attribute: attribute, value: value, members: members)
    }

    /// One attributes file. Malformed entries are skipped; numbers are read as their decimal text.
    static func parse(_ data: Data) -> Table {
        let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        return parse(root ?? [:])
    }

    fileprivate static func parse(_ root: [String: Any]) -> Table {
        guard let windows = root["windows"] as? [String: Any] else { return [:] }
        var table = Table()
        for (key, value) in windows {
            guard let wid = CGWindowID(key), let attributes = value as? [String: Any] else { continue }
            var parsed = [String: [String]]()
            for (name, raw) in attributes {
                let values = ((raw as? [Any]) ?? [raw]).compactMap(text).filter { !$0.isEmpty }
                if !values.isEmpty { parsed[name] = values }
            }
            if !parsed.isEmpty { table[wid] = parsed }
        }
        return table
    }

    /// Several files' tables: a later file's values replace an earlier one's for the same window and attribute.
    static func merge(_ tables: [Table]) -> Table {
        tables.reduce(into: Table()) { merged, table in
            for (wid, attributes) in table {
                merged[wid, default: [:]].merge(attributes) { _, later in later }
            }
        }
    }

    private static func text(_ raw: Any) -> String? {
        if let s = raw as? String { return s }
        if let n = raw as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID() { return n.stringValue }
        return nil
    }

    /// The files of `windowAttributesFiles`, read again only when one changed (size or modification time).
    enum AttributeFiles {
        private static var stamps = [String]()
        private static var cached = WindowAttributes()

        static func table() -> Table { read().windows }

        static func read() -> WindowAttributes {
            let paths = RuntimeFlags.windowAttributesFiles.map { NSString(string: $0).expandingTildeInPath }
            let now = paths.map(stamp)
            guard now != stamps else { return cached }
            cached = WindowAttributes.merge(paths.map { path in FileManager.default.contents(atPath: path).map(WindowAttributes.parse) ?? WindowAttributes() })
            stamps = now
            return cached
        }

        private static func stamp(_ path: String) -> String {
            guard let a = try? FileManager.default.attributesOfItem(atPath: path) else { return path + "|missing" }
            let modified = (a[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0
            return "\(path)|\(a[.size] ?? 0)|\(modified)"
        }
    }
}

/// What the attribute files say: the windows' attributes, a value's color, the macOS Desktops' names.
struct WindowAttributes: Equatable {
    struct Space: Equatable {
        let number: Int
        let name: String
        let color: String?
        /// What to open to go there; without one, AltTab focuses its most recently used window.
        var url: String?
    }

    var windows = WindowGroups.Table()
    /// Attribute -> value -> "#rrggbb".
    var colors = [String: [String: String]]()
    /// Attribute -> value -> the key, 1 to 9, that shows only it.
    var numbers = [String: [String: Int]]()
    /// By space id.
    var spaces = [UInt64: Space]()

    /// As read when the session started, so that drawing hundreds of tiles reads no file.
    static var current = WindowAttributes()

    static func refresh() {
        current = WindowGroups.AttributeFiles.read()
    }

    /// The window's value of `attribute`: its first, that of what it shows.
    func value(_ attribute: String, _ wid: CGWindowID?) -> String? {
        wid.flatMap { windows[$0]?[attribute]?.first }
    }

    /// Malformed entries are skipped.
    static func parse(_ data: Data) -> WindowAttributes {
        guard let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return WindowAttributes() }
        let colors = (root["colors"] as? [String: Any] ?? [:]).compactMapValues { ($0 as? [String: Any])?.compactMapValues { $0 as? String } }
        let numbers = (root["numbers"] as? [String: Any] ?? [:]).compactMapValues { ($0 as? [String: Any])?.compactMapValues { ($0 as? Int).flatMap { (1...9).contains($0) ? $0 : nil } } }
        var spaces = [UInt64: Space]()
        for (key, value) in root["spaces"] as? [String: Any] ?? [:] {
            guard let id = UInt64(key), let space = value as? [String: Any], let number = space["number"] as? Int, let name = space["name"] as? String else { continue }
            spaces[id] = Space(number: number, name: name, color: space["color"] as? String, url: space["url"] as? String)
        }
        return WindowAttributes(windows: WindowGroups.parse(root), colors: colors, numbers: numbers, spaces: spaces)
    }

    static func merge(_ all: [WindowAttributes]) -> WindowAttributes {
        all.reduce(into: WindowAttributes()) { merged, next in
            merged.windows = WindowGroups.merge([merged.windows, next.windows])
            merged.colors.merge(next.colors) { $0.merging($1) { _, later in later } }
            merged.numbers.merge(next.numbers) { $0.merging($1) { _, later in later } }
            merged.spaces.merge(next.spaces) { _, later in later }
        }
    }

    /// "#rrggbb" as red, green and blue from 0 to 1.
    static func rgb(_ hex: String) -> (CGFloat, CGFloat, CGFloat)? {
        guard hex.count == 7, hex.first == "#", let n = UInt32(hex.dropFirst(), radix: 16) else { return nil }
        return (CGFloat(n >> 16 & 0xff) / 255, CGFloat(n >> 8 & 0xff) / 255, CGFloat(n & 0xff) / 255)
    }
}
