import Cocoa

/// Around the titles (`TitlesPane`), on the right of the tiles: above them, the Desktops and the key of the tiles'
/// colors; below them, the most recently used windows that are no tiles, per Desktop. None of these is a tile:
/// `CursorEvents` presses them with `target(at:)` and `perform`, `TileOverView` hovers them with `hover`.
class SidePane: FlippedView {
    enum Target: Equatable {
        /// Turns a value of `windowColorAttribute` on or off, the others as they are.
        case toggle(String)
        /// Shows only the windows of this value; again, everything.
        case only(String)
        /// Everything on, or everything off.
        case toggleAll
        case showAll
        /// Whether the filter lasts beyond this session.
        case keep
        case space(CGSSpaceID)
        case window(CGWindowID)
    }

    private struct Item {
        let target: Target?
        let text: String
        let help: String
        let frame: CGRect
    }

    private static let rowHeight = CGFloat(24)
    private static let gap = CGFloat(8)
    private static let windowsPerSpace = 8
    private static let chipLinesMax = 5
    private var items = [Item]()
    private var cells = [SidePaneCell]()
    private var usedCells = 0
    /// The values in the key, on or off.
    private var values = [String]()
    private var hoveredSince = CFAbsoluteTime(0)
    /// Where a click was, until the pointer has left that part: what the click did must stay to be seen.
    private var pressed: (target: Target, point: NSPoint)?
    private var beforePreview: (selected: CGWindowID?, scrollOrigin: CGPoint)?
    /// The pointer passes over names on its way: only one it rests on is previewed.
    private static let previewDelay = CFAbsoluteTime(0.15)
    private var hoveredIndex: Int?
    private let hoverLayer = noAnimation { CALayer() }

    /// What a click on the hovered part does, or the window's full title.
    var hoveredHelp: String? { isHidden ? nil : hoveredIndex.map { items[$0].help } }

    init() {
        super.init(frame: .zero)
        isHidden = true
        wantsLayer = true
        hoverLayer.delegate = NoAnimationDelegate.shared
        hoverLayer.cornerRadius = 6
        hoverLayer.isHidden = true
        layer!.addSublayer(hoverLayer)
    }

    required init?(coder: NSCoder) {
        fatalError("Class only supports programmatic initialization")
    }

    /// Lays out both parts in `frame`, the pane's whole column, and returns what is left between them for the titles.
    func update(_ frame: CGRect, titlesHeight: CGFloat) -> CGRect {
        assignIfDifferent(&self.frame, frame)
        let hovered = hoveredIndex.map { items[$0].target }
        items.removeAll()
        usedCells = 0
        let keyHeight = min(layoutKey(layoutSpaces()), frame.height)
        let othersHeight = layoutOthers(frame.height - keyHeight, titlesHeight)
        for i in usedCells..<max(usedCells, cells.count) { assignIfDifferent(&cells[i].isHidden, true) }
        if let index = hoveredIndex, !items.indices.contains(index) || items[index].target != hovered { hoveredIndex = nil }
        updateHoverLayer()
        return CGRect(x: frame.minX, y: frame.minY + othersHeight, width: frame.width, height: frame.height - keyHeight - othersHeight)
    }

    // MARK: - layout

    /// The Desktops, the one shown marked; a click goes to one as it was left.
    private func layoutSpaces() -> CGFloat {
        let known = WindowAttributes.current.spaces
        let spaces = Spaces.idsAndIndexes.map { $0.0 }.filter { known.isEmpty || known[$0] != nil }.sorted { Self.name($0).number < Self.name($1).number }
        guard RuntimeFlags.titlesPaneOtherSpaces, spaces.count > 1 else { return 0 }
        let label = NSLocalizedString("Desktops", comment: "")
        let names = spaces.map(Self.name)
        let widths = [SidePaneCell.headingWidth(label)] + names.map { SidePaneCell.buttonWidth($0.short, hasDot: $0.color != nil) }
        let places = SidePaneLayoutTestable.flow(widths, width: frame.width, gap: 6)
        for (i, place) in places.enumerated() {
            let placeFrame = CGRect(x: place.x, y: CGFloat(place.line) * (Self.rowHeight + 4), width: min(widths[i], frame.width), height: Self.rowHeight)
            guard i > 0 else {
                add(placeFrame, nil, help: "", text: label, color: nil, style: .heading)
                continue
            }
            let isShown = Spaces.visibleSpaces.contains(spaces[i - 1])
            add(placeFrame, isShown ? nil : .space(spaces[i - 1]), help: Self.goTo(names[i - 1].text), text: names[i - 1].short, color: names[i - 1].color, style: .button(isShown))
        }
        return CGFloat((places.last?.line ?? 0) + 1) * (Self.rowHeight + 4) + Self.gap
    }

    /// From `y` down; returns where it ends.
    private func layoutKey(_ y: CGFloat) -> CGFloat {
        let attribute = RuntimeFlags.windowColorAttribute
        let chips = chips(attribute)
        values = chips.map { $0.value }
        guard !chips.isEmpty else { return y }
        let shown = WindowGroups.shown(attribute)
        var headingWidth = frame.width
        if WindowGroups.preview == nil, let filter = WindowGroups.filter, !filter.values.isEmpty {
            let isKept = WindowGroups.isKept
            let text = isKept ? NSLocalizedString("Kept", comment: "") : NSLocalizedString("Keep", comment: "")
            let width = SidePaneCell.buttonWidth(text)
            headingWidth -= width + 6
            add(CGRect(x: headingWidth + 6, y: y, width: width, height: Self.rowHeight), .keep,
                help: isKept ? NSLocalizedString("The next time, show every window again", comment: "") : NSLocalizedString("Show only these the next times too, until everything is on again", comment: ""),
                text: text, color: nil, style: .button(isKept))
        }
        let everything = NSLocalizedString("Show every window on this Desktop again", comment: "")
        let onlyValue = shown.flatMap { !$0.isInverted && $0.values.count == 1 ? $0.values.first : nil }
        add(CGRect(x: 0, y: y, width: headingWidth, height: Self.rowHeight), shown == nil ? nil : .showAll, help: everything,
            text: shown.map(Self.sentence) ?? attribute.capitalized, color: onlyValue.flatMap { WindowAttributes.color(attribute, $0) }, style: .heading)
        let all = NSLocalizedString("All", comment: "")
        let widths = [SidePaneCell.chipWidth(all, frame.width)] + chips.map { SidePaneCell.chipWidth($0.text, frame.width) }
        let places = SidePaneLayoutTestable.flow(widths, width: frame.width, gap: 6)
        var lines = 0
        for (i, place) in places.enumerated() where place.line < Self.chipLinesMax {
            lines = place.line + 1
            let chipFrame = CGRect(x: place.x, y: y + Self.rowHeight + 2 + CGFloat(place.line) * (Self.rowHeight + 4), width: widths[i], height: Self.rowHeight)
            guard i > 0 else {
                add(chipFrame, .toggleAll, help: shown == nil ? NSLocalizedString("Turn everything off, then turn on what you want to see", comment: "") : everything,
                    text: all, color: nil, style: .chip(shown == nil))
                continue
            }
            let (value, text, color) = chips[i - 1]
            let isOn = shown?.shows(value) ?? true
            // the box comes first: a point in it is in the chip as well
            items.append(Item(target: .toggle(value), text: (isOn ? "[x] " : "[ ] ") + text,
                help: String(format: isOn ? NSLocalizedString("Turn %@ off", comment: "") : NSLocalizedString("Turn %@ on", comment: ""), Self.name(value)),
                frame: CGRect(x: chipFrame.minX, y: chipFrame.minY, width: SidePaneCell.boxZoneWidth, height: chipFrame.height)))
            add(chipFrame, .only(value), help: WindowGroups.preview == nil && onlyValue == value ? everything : String(format: NSLocalizedString("Click to keep showing only %@, from every Desktop", comment: ""), Self.name(value)),
                text: text, color: color, style: .chip(isOn))
        }
        return y + Self.rowHeight + 2 + CGFloat(lines) * (Self.rowHeight + 4) + Self.gap
    }

    /// The values the windows have, on any Desktop, on or off: first the one whose window was used last. The windows
    /// without any come last.
    private func chips(_ attribute: String) -> [(value: String, text: String, color: NSColor?)] {
        guard !attribute.isEmpty else { return [] }
        let windows = Windows.filterable().sorted { $0.lastFocusOrder < $1.lastFocusOrder }
        let values = windows.map { WindowAttributes.current.value(attribute, $0.cgWindowId) ?? WindowFilter.other }
        let chips = SidePaneLayoutTestable.counted(values, last: WindowFilter.other)
        guard chips.contains(where: { $0.value != WindowFilter.other }) else { return [] }
        return chips.map { ($0.value, "\(Self.name($0.value)) \($0.count)", WindowAttributes.color(attribute, $0.value)) }
    }

    private static func name(_ value: String) -> String {
        value == WindowFilter.other ? NSLocalizedString("Other", comment: "Windows in no project") : value
    }

    private static func sentence(_ filter: WindowFilter) -> String {
        guard !filter.values.isEmpty else { return NSLocalizedString("Nothing is on", comment: "") }
        let names = filter.values.count > 3 ? String(filter.values.count) : filter.values.map(name).sorted().joined(separator: ", ")
        return String(format: filter.isInverted ? NSLocalizedString("Without %@", comment: "") : NSLocalizedString("Only %@", comment: ""), names)
    }

    private func layoutOthers(_ available: CGFloat, _ titlesHeight: CGFloat) -> CGFloat {
        guard RuntimeFlags.titlesPaneOtherSpaces else { return 0 }
        let windows = Windows.shownElsewhere()
        let spaces = windows.map(Self.space)
        // this Desktop first (its windows are here only while the tiles are narrowed), then the others by number
        let order = Set(spaces.compactMap { $0 }).sorted { (Spaces.visibleSpaces.contains($0) ? 0 : Self.name($0).number) < (Spaces.visibleSpaces.contains($1) ? 0 : Self.name($1).number) }
        func sections(_ rows: Int) -> [SidePaneLayoutTestable.Section] {
            SidePaneLayoutTestable.sections(spaces, spaces: order, perSpace: Self.windowsPerSpace, rows: rows)
        }
        func height(_ sections: [SidePaneLayoutTestable.Section]) -> CGFloat {
            sections.isEmpty ? 0 : CGFloat(sections.reduce(0) { $0 + 1 + $1.windows.count }) * Self.rowHeight + Self.gap
        }
        let room = SidePaneLayoutTestable.otherSpacesHeight(available: available, titles: titlesHeight, needed: height(sections(.max)))
        let shown = sections(max(0, Int((room - Self.gap) / Self.rowHeight)))
        let total = height(shown)
        var y = frame.height - total + Self.gap
        func addRow(_ target: Target, _ help: String, _ text: String, _ color: NSColor?, _ icon: CGImage?, _ style: SidePaneCell.Style) {
            add(CGRect(x: 0, y: y, width: frame.width, height: Self.rowHeight), target, help: help, text: text, color: color, icon: icon, style: style)
            y += Self.rowHeight
        }
        for section in shown {
            let count = spaces.filter { $0 == section.space }.count
            if Spaces.visibleSpaces.contains(section.space) {
                addRow(.showAll, NSLocalizedString("Show every window on this Desktop again", comment: ""),
                    String(format: NSLocalizedString("Also on this Desktop (%d)", comment: ""), count), nil, nil, .heading)
            } else {
                let space = Self.name(section.space)
                addRow(.space(section.space), Self.goTo(space.text), "\(space.text) (\(count))", space.color, nil, .heading)
            }
            for window in section.windows.map({ windows[$0] }) {
                guard let wid = window.cgWindowId else { continue }
                let title = TileView.title(window)
                addRow(.window(wid), title, title, WindowAttributes.color(wid), window.icon, .window)
            }
        }
        return total
    }

    private func add(_ frame: CGRect, _ target: Target?, help: String, text: String, color: NSColor?, icon: CGImage? = nil, style: SidePaneCell.Style) {
        if cells.count == usedCells {
            let cell = SidePaneCell()
            cells.append(cell)
            addSubview(cell)
        }
        let cell = cells[usedCells]
        usedCells += 1
        cell.update(frame, text, color, icon, style)
        assignIfDifferent(&cell.isHidden, false)
        items.append(Item(target: target, text: text, help: help, frame: frame))
    }

    private static func space(_ window: Window) -> CGSSpaceID? {
        window.spaceIds.first { Spaces.visibleSpaces.contains($0) } ?? window.spaceIds.first
    }

    private static func goTo(_ name: String) -> String {
        String(format: NSLocalizedString("Go to %@, as you left it", comment: "Desktop name"), name)
    }

    private static func name(_ id: CGSSpaceID) -> (number: Int, text: String, short: String, color: NSColor?) {
        let space = WindowAttributes.current.spaces[id]
        let number = space?.number ?? Spaces.idsAndIndexes.first { $0.0 == id }?.1 ?? Int(id)
        let desktop = String(format: NSLocalizedString("Desktop %d", comment: ""), number)
        let name = space.flatMap { $0.name == desktop ? nil : $0.name }
        return (number, [desktop, name].compactMap { $0 }.joined(separator: " · "), [String(number), name].compactMap { $0 }.joined(separator: " "),
            space?.color.flatMap(WindowAttributes.color))
    }

    // MARK: - mouse

    func contains(_ windowPoint: NSPoint) -> Bool {
        !isHidden && bounds.contains(convert(windowPoint, from: nil)) && !TilesView.titlesPane.contains(windowPoint)
    }

    func target(at windowPoint: NSPoint) -> Target? {
        index(at: windowPoint).flatMap { items[$0].target }
    }

    private func index(at windowPoint: NSPoint) -> Int? {
        guard contains(windowPoint) else { return nil }
        let point = convert(windowPoint, from: nil)
        return items.firstIndex { $0.target != nil && $0.frame.contains(point) }
    }

    /// Whether the pointer is on the pane, titles aside.
    func hover(_ windowPoint: NSPoint) -> Bool {
        let index = index(at: windowPoint)
        if index != hoveredIndex {
            if index.map({ items[$0].target }) != hoveredIndex.map({ items[$0].target }) { hoveredSince = CFAbsoluteTimeGetCurrent() }
            hoveredIndex = index
            caTransaction { updateHoverLayer() }
            TilesView.updateSelectedTitle()
        }
        if let pressed, index.map({ items[$0].target }) != pressed.target, hypot(windowPoint.x - pressed.point.x, windowPoint.y - pressed.point.y) > 6 { self.pressed = nil }
        if pressed == nil && CFAbsoluteTimeGetCurrent() - hoveredSince > Self.previewDelay { preview(index) }
        return contains(windowPoint)
    }

    /// Shows what a click on the name of part `index` would, until it is another part's turn or none's.
    private func preview(_ index: Int?) {
        var filter: WindowFilter?
        if let index, case .only(let value) = items[index].target { filter = WindowFilter(attribute: RuntimeFlags.windowColorAttribute, values: [value], isInverted: false) }
        if filter == WindowGroups.filter { filter = nil }
        guard filter != WindowGroups.preview, !isHidden else { return }
        if WindowGroups.preview == nil { beforePreview = (Windows.selectedWindow()?.cgWindowId, TilesView.currentScrollOrigin()) }
        WindowGroups.preview = filter
        Diagnostics.log("SIDEPANE", "preview \(filter?.values.first ?? "ends")")
        TilesView.holdGrid(true)
        if filter != nil {
            App.showOtherGroup()
        } else {
            App.showGroupAgain(beforePreview?.selected, beforePreview?.scrollOrigin ?? .zero)
            TilesView.holdGrid(false)
        }
    }

    /// As when the pointer rests on part `index`, or on none.
    func rest(on index: Int?) -> Bool {
        guard !isHidden, index.map(items.indices.contains) ?? true else { return false }
        preview(index)
        return true
    }

    private func updateHoverLayer() {
        hoverLayer.isHidden = hoveredIndex == nil
        guard let hoveredIndex else { return }
        hoverLayer.frame = items[hoveredIndex].frame
        hoverLayer.backgroundColor = Appearance.highlightHoveredBackgroundColor.cgColor
    }

    /// What is shown, for `--side-pane`: a check from a shell that cannot send clicks.
    struct Part: Codable {
        let text: String
        let help: String
        let frame: CGRect
        /// "" for a part that does nothing
        let target: String
        /// whether the pointer in its middle finds it
        let isHit: Bool
    }

    func parts() -> [Part] {
        guard !isHidden else { return [] }
        return items.map { item in
            Part(text: item.text, help: item.help, frame: item.frame, target: item.target.map { "\($0)" } ?? "",
                isHit: target(at: convert(CGPoint(x: item.frame.midX, y: item.frame.midY), to: nil)) == item.target)
        }
    }

    /// Does what a click on part `index` does.
    func press(_ index: Int) -> Bool {
        guard !isHidden, items.indices.contains(index), let target = items[index].target else { return false }
        perform(target)
        return true
    }

    func perform(_ target: Target) {
        Diagnostics.log("SIDEPANE", "\(target)")
        pressed = (target, TilesPanel.shared.mouseLocationOutsideOfEventStream)
        WindowGroups.preview = nil
        TilesView.holdGrid(false)
        switch target {
        case .toggle(let value): filter { WindowFilter.toggling(value, $0, $1, all: values) }
        case .only(let value): filter { WindowFilter.only(value, $0, $1) }
        case .toggleAll: filter { WindowFilter.togglingAll($0, $1) }
        case .showAll: filter { _, _ in nil }
        case .keep:
            WindowGroups.keep(WindowGroups.isKept ? nil : WindowGroups.filter)
            App.refreshUi(true)
        case .space(let id):
            // whoever names the Desktops knows how to show one as it was left, whatever windows AltTab knows there
            if let url = WindowAttributes.current.spaces[id]?.url.flatMap(URL.init) {
                App.suppressFocusTargetUntilHide(reason: "side-pane-click space=\(id)")
                App.hideUi(true)
                let configuration = NSWorkspace.OpenConfiguration()
                configuration.activates = false
                NSWorkspace.shared.open(url, configuration: configuration)
            } else if let wid = (Windows.shownElsewhere().first { Self.space($0) == id }?.cgWindowId) {
                perform(.window(wid))
            }
        case .window(let wid):
            guard let window = (Windows.list.first { $0.cgWindowId == wid }) else { return }
            // as a click on a tile: releasing the hold key must not focus the selected tile after this
            Diagnostics.startSwitchTiming("mouseClick")
            App.suppressFocusTargetUntilHide(reason: "side-pane-click target=#\(wid)")
            App.focusSelectedWindow(window)
        }
    }

    private func filter(_ change: (String, WindowFilter?) -> WindowFilter?) {
        let attribute = RuntimeFlags.windowColorAttribute
        WindowGroups.set(change(attribute, WindowGroups.shown(attribute)))
        App.showOtherGroup()
    }
}

/// A heading, a color of the key, or a window.
private class SidePaneCell: FlippedView {
    enum Style: Equatable {
        case heading, window
        /// A checkbox and a name.
        case chip(Bool)
        case button(Bool)
    }

    /// How much of a chip's left turns it on or off.
    static let boxZoneWidth = CGFloat(26)

    private static let iconSize = CGFloat(16)
    private static let dotSize = CGFloat(10)
    private static let boxSize = CGFloat(13)
    private static let headingFont = NSFont.systemFont(ofSize: 13, weight: .semibold)
    private static let chipFont = NSFont.systemFont(ofSize: 12, weight: .medium)
    private let mark = noAnimation { CALayer() }
    private let check = noAnimation { CAShapeLayer() }
    private let icon = LightImageLayer()
    private let label = TileTitleView(font: NSFont.systemFont(ofSize: 13))

    convenience init() {
        self.init(frame: .zero)
        wantsLayer = true
        layer!.delegate = NoAnimationDelegate.shared
        mark.delegate = NoAnimationDelegate.shared
        layer!.addSublayer(mark)
        check.delegate = NoAnimationDelegate.shared
        check.path = {
            let path = CGMutablePath()
            path.addLines(between: [CGPoint(x: 3, y: 6.5), CGPoint(x: 5.5, y: 9.5), CGPoint(x: 10, y: 3.5)])
            return path
        }()
        check.fillColor = nil
        check.strokeColor = NSColor.white.cgColor
        check.lineWidth = 1.8
        check.lineCap = .round
        check.lineJoin = .round
        mark.addSublayer(check)
        layer!.addSublayer(icon)
        addSubview(label)
        label.usesSingleLineMode = true
    }

    static func chipWidth(_ text: String, _ max: CGFloat) -> CGFloat {
        // 4: the label's own insets
        min(max, buttonWidth(text) + boxZoneWidth - 8)
    }

    static func buttonWidth(_ text: String, hasDot: Bool = false) -> CGFloat {
        ceil((text as NSString).size(withAttributes: [.font: chipFont]).width) + 4 + 16 + (hasDot ? dotSize + 5 : 0)
    }

    static func headingWidth(_ text: String) -> CGFloat {
        ceil((text as NSString).size(withAttributes: [.font: headingFont]).width) + 16
    }

    func update(_ newFrame: CGRect, _ text: String, _ color: NSColor?, _ image: CGImage?, _ style: Style) {
        assignIfDifferent(&frame, newFrame)
        icon.isHidden = image == nil
        if let image {
            icon.updateContents(.cgImage(image), NSSize(width: Self.iconSize, height: Self.iconSize))
            icon.frame.origin = CGPoint(x: 8, y: (newFrame.height - Self.iconSize) / 2)
        }
        mark.isHidden = color == nil
        mark.backgroundColor = color?.cgColor
        mark.borderWidth = 0
        check.isHidden = true
        var labelX = CGFloat(8), font = NSFont.systemFont(ofSize: 13), alpha = Float(1), background: CGColor?
        switch style {
        case .window:
            mark.frame = CGRect(x: 1, y: 5, width: 3, height: newFrame.height - 10)
            labelX = 8 + Self.iconSize + 6
        case .heading:
            mark.frame = CGRect(x: 8, y: (newFrame.height - Self.dotSize) / 2, width: Self.dotSize, height: Self.dotSize)
            labelX = color == nil ? 6 : 8 + Self.dotSize + 5
            font = Self.headingFont
        case .chip(let isOn):
            let boxColor = color ?? NSColor.systemGray
            mark.isHidden = false
            mark.frame = CGRect(x: 8, y: (newFrame.height - Self.boxSize) / 2, width: Self.boxSize, height: Self.boxSize)
            mark.backgroundColor = isOn ? boxColor.cgColor : nil
            mark.borderColor = boxColor.cgColor
            mark.borderWidth = 1.5
            check.isHidden = !isOn
            labelX = Self.boxZoneWidth - 2
            font = Self.chipFont
            background = boxColor.withAlphaComponent(isOn ? 0.18 : 0.06).cgColor
            alpha = isOn ? 1 : 0.6
        case .button(let isOn):
            mark.frame = CGRect(x: 8, y: (newFrame.height - Self.dotSize) / 2, width: Self.dotSize, height: Self.dotSize)
            labelX = color == nil ? 8 : 8 + Self.dotSize + 5
            font = Self.chipFont
            background = Appearance.fontColor.withAlphaComponent(isOn ? 0.3 : 0.1).cgColor
        }
        switch style {
        case .chip: mark.cornerRadius = 3
        default: mark.cornerRadius = min(mark.frame.width, mark.frame.height) / 2
        }
        layer!.cornerRadius = 6
        layer!.backgroundColor = background
        layer!.opacity = alpha
        if label.font != font {
            label.font = font
            label.fixHeight()
        }
        if label.stringValue != text { label.stringValue = text }
        if label.textColor != Appearance.fontColor { label.textColor = Appearance.fontColor }
        label.updateTruncationModeIfNeeded()
        if label.frame.height == 0 { label.fixHeight() }
        label.setWidth(newFrame.width - labelX - 6)
        assignIfDifferent(&label.frame.origin, CGPoint(x: labelX, y: ((newFrame.height - label.frame.height) / 2).rounded()))
    }
}

extension WindowAttributes {
    /// The color of the window's value of `windowColorAttribute`, if a file gives one.
    static func color(_ wid: CGWindowID?) -> NSColor? {
        let attribute = RuntimeFlags.windowColorAttribute
        guard !attribute.isEmpty, let value = current.value(attribute, wid) else { return nil }
        return color(attribute, value)
    }

    static func color(_ attribute: String, _ value: String) -> NSColor? {
        current.colors[attribute]?[value].flatMap(color)
    }

    static func color(_ hex: String) -> NSColor? {
        rgb(hex).map { NSColor(srgbRed: $0.0, green: $0.1, blue: $0.2, alpha: 1) }
    }
}
