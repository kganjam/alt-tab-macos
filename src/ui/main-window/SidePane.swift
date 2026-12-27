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
        /// What resting on it shows as tiles.
        var preview: WindowGroups.Preview?
    }

    private static let rowHeight = CGFloat(24)
    private static let gap = CGFloat(8)
    private static let windowsPerSpace = 8
    private static let valueLinesMax = 12
    private var items = [Item]()
    private var cells = [SidePaneCell]()
    private var usedCells = 0
    /// The values in the key, on or off.
    private var values = [String]()
    private var hoveredSince = CFAbsoluteTime(0)
    /// Where a click was, until the pointer has left that part: what the click did must stay to be seen.
    private var pressed: (target: Target, point: NSPoint)?
    /// Where the pointer was when the preview last changed. A preview lays the panel out again: whatever that brings
    /// under a resting pointer, only a pointer that moves asks for another.
    private var previewedAt: NSPoint?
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

    /// The Desktops, the one shown marked; resting on one shows its windows, a click goes there as it was left.
    private func layoutSpaces() -> CGFloat {
        let known = WindowAttributes.current.spaces
        let spaces = Spaces.idsAndIndexes.map { $0.0 }.filter { known.isEmpty || known[$0] != nil }.sorted { Self.name($0).number < Self.name($1).number }
        guard RuntimeFlags.titlesPaneOtherSpaces, spaces.count > 1 else { return 0 }
        add(CGRect(x: 0, y: 0, width: frame.width, height: Self.rowHeight), nil, help: "", text: NSLocalizedString("Desktops", comment: ""), color: nil, style: .heading)
        let names = spaces.map(Self.name)
        let widths = names.map { SidePaneCell.buttonWidth($0.short, hasDot: $0.color != nil) }
        let places = SidePaneLayoutTestable.flow(widths, width: frame.width, gap: 6)
        for (i, place) in places.enumerated() {
            let placeFrame = CGRect(x: place.x, y: Self.rowHeight + 2 + CGFloat(place.line) * (Self.rowHeight + 4), width: min(widths[i], frame.width), height: Self.rowHeight)
            let isShown = Spaces.visibleSpaces.contains(spaces[i])
            // the one you are on: with a filter, its windows are what a click brings back
            add(placeFrame, isShown ? WindowGroups.filter.map { _ in .showAll } : .space(spaces[i]),
                help: isShown ? NSLocalizedString("Show every window on this Desktop again", comment: "") : Self.goTo(names[i].text),
                text: names[i].short, color: names[i].color, style: .button(isShown), preview: .space(spaces[i]))
        }
        return Self.rowHeight + 2 + CGFloat((places.last?.line ?? 0) + 1) * (Self.rowHeight + 4) + Self.gap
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
        // the most recently used first, down the columns; "All" is above them, with the heading's meaning
        let all = NSLocalizedString("All", comment: "")
        let rows = [(value: String?.none, text: all, color: NSColor?.none)] + chips.map { (value: String?.some($0.value), text: $0.text, color: $0.color) }
        let (columns, lines) = SidePaneLayoutTestable.grid(rows.count, width: frame.width, minWidth: SidePaneCell.valueWidthMin, gap: 6, maxLines: Self.valueLinesMax)
        let numbers = WindowAttributes.current.numbers[attribute] ?? [:]
        let width = ((frame.width - CGFloat(columns - 1) * 6) / CGFloat(columns)).rounded(.down)
        for (i, row) in rows.enumerated() {
            let rowFrame = CGRect(x: CGFloat(i / lines) * (width + 6), y: y + Self.rowHeight + 2 + CGFloat(i % lines) * (Self.rowHeight + 2), width: width, height: Self.rowHeight)
            guard let value = row.value else {
                add(rowFrame, .toggleAll, help: shown == nil ? NSLocalizedString("Hide everything, then show what you want to see", comment: "") : everything,
                    text: all, color: nil, style: .value(isOn: shown == nil, isOnly: nil, digit: numbers.isEmpty ? nil : 0))
                continue
            }
            let isOn = shown?.shows(value) ?? true, isOnly = onlyValue == value && WindowGroups.preview == nil
            let name = Self.name(value)
            let only = isOnly ? everything : String(format: NSLocalizedString("Click to keep showing only %@, from every Desktop", comment: ""), name)
            let preview = WindowGroups.Preview.values(WindowFilter(attribute: attribute, values: [value], isInverted: false))
            // the icons come first: a point on them is on the row as well
            func addIcon(_ target: Target, _ text: String, _ help: String, _ x: CGFloat, _ preview: WindowGroups.Preview?) {
                items.append(Item(target: target, text: text, help: help, frame: CGRect(x: x, y: rowFrame.minY, width: SidePaneCell.iconZoneWidth, height: rowFrame.height), preview: preview))
            }
            addIcon(.toggle(value), (isOn ? "[hide] " : "[show] ") + row.text,
                String(format: isOn ? NSLocalizedString("Hide %@", comment: "") : NSLocalizedString("Show %@ too", comment: ""), name), rowFrame.minX, nil)
            addIcon(.only(value), (isOnly ? "[everything] " : "[only] ") + row.text, only, rowFrame.maxX - SidePaneCell.iconZoneWidth, preview)
            add(rowFrame, .only(value), help: only, text: row.text, color: row.color, style: .value(isOn: isOn, isOnly: isOnly, digit: numbers[value]), preview: preview)
        }
        return y + Self.rowHeight + 2 + CGFloat(lines) * (Self.rowHeight + 2) + Self.gap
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

    private func add(_ frame: CGRect, _ target: Target?, help: String, text: String, color: NSColor?, icon: CGImage? = nil, style: SidePaneCell.Style, preview: WindowGroups.Preview? = nil) {
        if cells.count == usedCells {
            let cell = SidePaneCell()
            cells.append(cell)
            addSubview(cell)
        }
        let cell = cells[usedCells]
        usedCells += 1
        cell.update(frame, text, color, icon, style)
        assignIfDifferent(&cell.isHidden, false)
        items.append(Item(target: target, text: text, help: help, frame: frame, preview: preview))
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
        if pressed == nil && CFAbsoluteTimeGetCurrent() - hoveredSince > Self.previewDelay && NSEvent.mouseLocation != previewedAt { preview(index) }
        return contains(windowPoint)
    }

    /// Shows what a click on part `index` would, until it is another part's turn or none's.
    private func preview(_ index: Int?) {
        var wanted = index.flatMap { items[$0].preview }
        if case .values(let filter) = wanted, filter == WindowGroups.filter { wanted = nil }
        guard wanted != WindowGroups.preview, !isHidden else { return }
        if WindowGroups.preview == nil { beforePreview = (Windows.selectedWindow()?.cgWindowId, TilesView.currentScrollOrigin()) }
        WindowGroups.preview = wanted
        previewedAt = NSEvent.mouseLocation
        Diagnostics.log("SIDEPANE", "preview \(wanted.map { _ in index.map { items[$0].text } ?? "" } ?? "ends")")
        if wanted != nil {
            App.showOtherGroup()
        } else {
            App.showGroupAgain(beforePreview?.selected, beforePreview?.scrollOrigin ?? .zero)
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

    /// What a click on the name with this number does; 0: every window again. False if no value here has it.
    func pressDigit(_ digit: Int) -> Bool {
        guard !isHidden, !values.isEmpty else { return false }
        if digit == 0 {
            if WindowGroups.filter != nil { perform(.showAll) }
            return true
        }
        guard let value = (WindowAttributes.current.numbers[RuntimeFlags.windowColorAttribute]?.first { $0.value == digit && values.contains($0.key) }?.key) else { return false }
        perform(.only(value))
        return true
    }

    func perform(_ target: Target) {
        Diagnostics.log("SIDEPANE", "\(target)")
        pressed = (target, TilesPanel.shared.mouseLocationOutsideOfEventStream)
        WindowGroups.preview = nil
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
        /// A value of the key: an eye (shown or hidden), its color and name, and whether it is the only one shown (nil:
        /// nothing to mark), and the key that does what a click on it does.
        case value(isOn: Bool, isOnly: Bool?, digit: Int?)
        case button(Bool)
    }

    /// The part of a value's row an icon takes, at either end.
    static let iconZoneWidth = CGFloat(26)
    static let valueWidthMin = CGFloat(190)

    private static let iconSize = CGFloat(16)
    private static let dotSize = CGFloat(10)
    private static let headingFont = NSFont.systemFont(ofSize: 13, weight: .semibold)
    private static let chipFont = NSFont.systemFont(ofSize: 12, weight: .medium)
    private let mark = noAnimation { CALayer() }
    private let eye = NSImageView()
    private let only = NSImageView()
    private let number = TileTitleView(font: NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .regular))
    private let icon = LightImageLayer()
    private let label = TileTitleView(font: NSFont.systemFont(ofSize: 13))

    convenience init() {
        self.init(frame: .zero)
        wantsLayer = true
        layer!.delegate = NoAnimationDelegate.shared
        mark.delegate = NoAnimationDelegate.shared
        layer!.addSublayer(mark)
        for symbol in [eye, only] {
            symbol.imageScaling = .scaleNone
            symbol.isHidden = true
            addSubview(symbol)
        }
        layer!.addSublayer(icon)
        addSubview(label)
        label.usesSingleLineMode = true
        number.isHidden = true
        addSubview(number)
    }

    static func buttonWidth(_ text: String, hasDot: Bool = false) -> CGFloat {
        ceil((text as NSString).size(withAttributes: [.font: chipFont]).width) + 4 + 16 + (hasDot ? dotSize + 5 : 0)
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
        eye.isHidden = true
        only.isHidden = true
        number.isHidden = true
        var labelX = CGFloat(8), font = NSFont.systemFont(ofSize: 13), labelRight = CGFloat(6), labelAlpha = CGFloat(1), background: CGColor?
        mark.opacity = 1
        switch style {
        case .window:
            mark.frame = CGRect(x: 1, y: 5, width: 3, height: newFrame.height - 10)
            labelX = 8 + Self.iconSize + 6
        case .heading:
            mark.frame = CGRect(x: 8, y: (newFrame.height - Self.dotSize) / 2, width: Self.dotSize, height: Self.dotSize)
            labelX = color == nil ? 6 : 8 + Self.dotSize + 5
            font = Self.headingFont
        case .value(let isOn, let isOnly, let digit):
            mark.frame = CGRect(x: Self.iconZoneWidth, y: (newFrame.height - Self.dotSize) / 2, width: Self.dotSize, height: Self.dotSize)
            mark.opacity = isOn ? 1 : 0.4
            labelX = Self.iconZoneWidth + (color == nil ? 0 : Self.dotSize + 5)
            labelRight = Self.iconZoneWidth + (digit == nil ? 0 : 12)
            if let digit { show(number, "\(digit)", newFrame.width - Self.iconZoneWidth - 12) }
            font = Self.chipFont
            background = (color ?? .systemGray).withAlphaComponent(isOnly == true ? 0.35 : isOn ? 0.14 : 0.04).cgColor
            show(eye, isOn ? "eye" : "eye.slash", isOn ? 0.9 : 0.45, 0)
            if let isOnly { show(only, isOnly ? "record.circle.fill" : "record.circle", isOnly ? 1 : 0.4, newFrame.width - Self.iconZoneWidth) }
            labelAlpha = isOn ? 1 : 0.5
        case .button(let isOn):
            mark.frame = CGRect(x: 8, y: (newFrame.height - Self.dotSize) / 2, width: Self.dotSize, height: Self.dotSize)
            labelX = color == nil ? 8 : 8 + Self.dotSize + 5
            font = Self.chipFont
            background = Appearance.fontColor.withAlphaComponent(isOn ? 0.3 : 0.1).cgColor
        }
        mark.cornerRadius = min(mark.frame.width, mark.frame.height) / 2
        layer!.cornerRadius = 6
        layer!.backgroundColor = background
        if label.font != font {
            label.font = font
            label.fixHeight()
        }
        if label.stringValue != text { label.stringValue = text }
        if label.textColor != Appearance.fontColor { label.textColor = Appearance.fontColor }
        label.alphaValue = labelAlpha
        label.updateTruncationModeIfNeeded()
        if label.frame.height == 0 { label.fixHeight() }
        label.setWidth(newFrame.width - labelX - labelRight)
        assignIfDifferent(&label.frame.origin, CGPoint(x: labelX, y: ((newFrame.height - label.frame.height) / 2).rounded()))
    }
}

private extension SidePaneCell {
    private static var symbols = [String: NSImage]()

    func show(_ number: TileTitleView, _ digit: String, _ x: CGFloat) {
        number.isHidden = false
        if number.stringValue != digit { number.stringValue = digit }
        if number.textColor != Appearance.fontColor { number.textColor = Appearance.fontColor }
        number.alphaValue = 0.6
        number.fixHeight()
        number.setWidth(14)
        number.frame.origin = CGPoint(x: x, y: ((frame.height - number.frame.height) / 2).rounded())
    }

    func show(_ view: NSImageView, _ symbol: String, _ alpha: CGFloat, _ x: CGFloat) {
        guard #available(macOS 11.0, *) else { return }
        if Self.symbols[symbol] == nil {
            Self.symbols[symbol] = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?.withSymbolConfiguration(.init(pointSize: 12, weight: .medium))
        }
        view.isHidden = false
        view.image = Self.symbols[symbol]
        view.contentTintColor = Appearance.fontColor
        view.alphaValue = alpha
        view.frame = CGRect(x: x, y: 0, width: Self.iconZoneWidth, height: frame.height)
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
