import Cocoa

/// Around the titles (`TitlesPane`), on the right of the tiles: above them, the Desktop's name and the key of the
/// tiles' colors; below them, the most recently used windows that are no tiles, per Desktop. None of these is a tile:
/// `CursorEvents` presses them with `target(at:)` and `perform`, `TileOverView` hovers them with `hover`.
class SidePane: FlippedView {
    enum Target: Equatable {
        /// Shows only the tiles of this value of `windowColorAttribute`; pressed again, all of them.
        case value(String)
        case allTiles
        /// A Desktop's heading stands for its most recently used window: focusing it brings the Desktop as it was left.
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
    private static let chipLinesMax = 3
    private var items = [Item]()
    private var cells = [SidePaneCell]()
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
        let keyHeight = min(layoutKey(), frame.height)
        let othersHeight = layoutOthers(frame.height - keyHeight, titlesHeight)
        for i in items.count..<max(items.count, cells.count) { assignIfDifferent(&cells[i].isHidden, true) }
        if let index = hoveredIndex, !items.indices.contains(index) || items[index].target != hovered { hoveredIndex = nil }
        updateHoverLayer()
        return CGRect(x: frame.minX, y: frame.minY + othersHeight, width: frame.width, height: frame.height - keyHeight - othersHeight)
    }

    // MARK: - layout

    private func layoutKey() -> CGFloat {
        let attribute = RuntimeFlags.windowColorAttribute
        guard !attribute.isEmpty || RuntimeFlags.titlesPaneOtherSpaces else { return 0 }
        let only = WindowGroups.narrowed(to: attribute)
        let space = Self.name(Spaces.currentSpaceId)
        add(CGRect(x: 0, y: 0, width: frame.width, height: Self.rowHeight), only == nil ? nil : .allTiles,
            help: NSLocalizedString("Show every window on this Desktop again", comment: ""),
            text: only.map { String(format: NSLocalizedString("%@: only %@ (show all)", comment: "Desktop name, then the only project shown"), space.text, $0) } ?? space.text,
            color: space.color, style: .heading)
        let chips = chips(attribute)
        let widths = chips.map { SidePaneCell.chipWidth($0.text, frame.width) }
        let places = SidePaneLayoutTestable.flow(widths, width: frame.width, gap: 6)
        var lines = 0
        for (i, place) in places.enumerated() where place.line < Self.chipLinesMax {
            lines = place.line + 1
            let value = chips[i].value
            add(CGRect(x: place.x, y: Self.rowHeight + 2 + CGFloat(place.line) * (Self.rowHeight + 4), width: widths[i], height: Self.rowHeight), .value(value),
                help: only == value ? NSLocalizedString("Show every window on this Desktop again", comment: "") : String(format: NSLocalizedString("Show only %@", comment: ""), value),
                text: chips[i].text, color: chips[i].color, style: .chip(only.map { $0 == value }))
        }
        return Self.rowHeight + 2 + CGFloat(lines) * (Self.rowHeight + 4) + Self.gap
    }

    /// The values of the windows on this Desktop, narrowed or not, the most frequent first.
    private func chips(_ attribute: String) -> [(value: String, text: String, color: NSColor)] {
        guard !attribute.isEmpty else { return [] }
        let values = Windows.shownWithoutGroups().compactMap { WindowAttributes.current.value(attribute, $0.cgWindowId) }
        return Dictionary(grouping: values) { $0 }.compactMap { value, all in
            WindowAttributes.color(attribute, value).map { (value, "\(value) \(all.count)", all.count, $0) }
        }.sorted { ($1.2, $0.0) < ($0.2, $1.0) }.map { ($0.0, $0.1, $0.3) }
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
            guard let first = windows[section.windows[0]].cgWindowId else { continue }
            let count = spaces.filter { $0 == section.space }.count
            if Spaces.visibleSpaces.contains(section.space) {
                addRow(.allTiles, NSLocalizedString("Show every window on this Desktop again", comment: ""),
                    String(format: NSLocalizedString("Also on this Desktop (%d)", comment: ""), count), nil, nil, .heading)
            } else {
                let space = Self.name(section.space)
                addRow(.window(first), String(format: NSLocalizedString("Go to %@", comment: "Desktop name"), space.text), "\(space.text) (\(count))", space.color, nil, .heading)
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
        if cells.count == items.count {
            let cell = SidePaneCell()
            cells.append(cell)
            addSubview(cell)
        }
        let cell = cells[items.count]
        cell.update(frame, text, color, icon, style)
        assignIfDifferent(&cell.isHidden, false)
        items.append(Item(target: target, text: text, help: help, frame: frame))
    }

    private static func space(_ window: Window) -> CGSSpaceID? {
        window.spaceIds.first { Spaces.visibleSpaces.contains($0) } ?? window.spaceIds.first
    }

    private static func name(_ id: CGSSpaceID) -> (number: Int, text: String, color: NSColor?) {
        let space = WindowAttributes.current.spaces[id]
        let number = space?.number ?? Spaces.idsAndIndexes.first { $0.0 == id }?.1 ?? Int(id)
        let desktop = String(format: NSLocalizedString("Desktop %d", comment: ""), number)
        return (number, [desktop, space?.name].compactMap { $0 }.joined(separator: " · "), space?.color.flatMap(WindowAttributes.color))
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
            hoveredIndex = index
            caTransaction { updateHoverLayer() }
            TilesView.updateSelectedTitle()
        }
        return contains(windowPoint)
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
        switch target {
        case .value(let value):
            WindowGroups.toggle(RuntimeFlags.windowColorAttribute, value)
            App.showOtherGroup()
        case .allTiles:
            WindowGroups.showAll()
            App.showOtherGroup()
        case .window(let wid):
            guard let window = (Windows.list.first { $0.cgWindowId == wid }) else { return }
            // as a click on a tile: releasing the hold key must not focus the selected tile after this
            Diagnostics.startSwitchTiming("mouseClick")
            App.suppressFocusTargetUntilHide(reason: "side-pane-click target=#\(wid)")
            App.focusSelectedWindow(window)
        }
    }
}

/// A heading, a color of the key, or a window.
private class SidePaneCell: FlippedView {
    enum Style: Equatable {
        case heading, window
        /// Whether it is the only color shown; nil when all are.
        case chip(Bool?)
    }

    private static let iconSize = CGFloat(16)
    private static let dotSize = CGFloat(10)
    private static let chipFont = NSFont.systemFont(ofSize: 12, weight: .medium)
    private let mark = noAnimation { CALayer() }
    private let icon = LightImageLayer()
    private let label = TileTitleView(font: NSFont.systemFont(ofSize: 13))

    convenience init() {
        self.init(frame: .zero)
        wantsLayer = true
        layer!.delegate = NoAnimationDelegate.shared
        mark.delegate = NoAnimationDelegate.shared
        layer!.addSublayer(mark)
        layer!.addSublayer(icon)
        addSubview(label)
        label.usesSingleLineMode = true
    }

    static func chipWidth(_ text: String, _ max: CGFloat) -> CGFloat {
        // 4: the label's own insets
        min(max, ceil((text as NSString).size(withAttributes: [.font: chipFont]).width) + 4 + dotSize + 22)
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
        var labelX = CGFloat(8), font = NSFont.systemFont(ofSize: 13), alpha = Float(1), border = CGFloat(0), background: CGColor?
        switch style {
        case .window:
            mark.frame = CGRect(x: 1, y: 5, width: 3, height: newFrame.height - 10)
            labelX = 8 + Self.iconSize + 6
        case .heading:
            mark.frame = CGRect(x: 8, y: (newFrame.height - Self.dotSize) / 2, width: Self.dotSize, height: Self.dotSize)
            labelX = color == nil ? 6 : 8 + Self.dotSize + 5
            font = NSFont.systemFont(ofSize: 13, weight: .semibold)
        case .chip(let isOnly):
            mark.frame = CGRect(x: 8, y: (newFrame.height - Self.dotSize) / 2, width: Self.dotSize, height: Self.dotSize)
            labelX = 8 + Self.dotSize + 4
            font = Self.chipFont
            background = color?.withAlphaComponent(0.18).cgColor
            alpha = isOnly == false ? 0.55 : 1
            border = isOnly == true ? 2 : 0
        }
        mark.cornerRadius = min(mark.frame.width, mark.frame.height) / 2
        layer!.cornerRadius = 6
        layer!.backgroundColor = background
        layer!.borderColor = color?.cgColor
        layer!.borderWidth = border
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
