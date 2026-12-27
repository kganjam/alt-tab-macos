import Cocoa

/// The titles of the windows shown as tiles, in the same order, on the right of the tiles.
/// A row stands for its tile: `TileOverView.updateHover` and `CursorEvents.findTile` turn the pointer's
/// position into that tile, so hovering or clicking a title does what it does on the tile.
class TitlesPane: ScrollView {
    static let gap = CGFloat(16)
    static let rowHeight = CGFloat(24)
    private var tiles = [TileView]()
    /// Only the rows in view exist. Window `i` uses row `i % rows.count`, so scrolling redraws only the titles that come into view.
    private var rows = [TitlesPaneRow]()
    private let underLayer = TileUnderLayer()

    /// rows are placed on every scroll step, so scrolling must go through the main thread
    override class var isCompatibleWithResponsiveScrolling: Bool { false }

    init() {
        super.init(FlippedView(frame: .zero))
        isHidden = true
        documentView!.setAccessibilityChildren([]) // the tiles already expose the same windows
        documentView!.layer!.addSublayer(underLayer)
        contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(self, selector: #selector(showRowsInView), name: NSView.boundsDidChangeNotification, object: contentView)
    }

    required init?(coder: NSCoder) {
        fatalError("Class only supports programmatic initialization")
    }

    /// the grid doesn't move, so there are no new thumbnails to capture
    override func afterScroll(_ reason: String, force: Bool = false) {}

    func update(_ tiles: [TileView], _ frame: CGRect) {
        self.tiles = tiles
        assignIfDifferent(&self.frame, frame)
        let size = NSSize(width: frame.width, height: max(CGFloat(tiles.count) * Self.rowHeight, frame.height))
        if documentView!.frame.size != size { documentView!.frame.size = size }
        underLayer.frame = CGRect(origin: .zero, size: size)
        addMissingRows()
        scroll(toY: contentView.bounds.minY)
        showRowsInView()
    }

    func updateHighlight(focusedView: TileView?, hoveredView: TileView?) {
        guard !isHidden else { return }
        underLayer.updateHighlight(focusedRect: rowFrame(focusedView), hoveredRect: rowFrame(hoveredView), cornerRadius: 6, borderWidth: 2)
    }

    /// Scrolls to the tile's row, with a row of context above and below. Returns whether the titles moved.
    @discardableResult func reveal(_ tile: TileView) -> Bool {
        guard !isHidden, let frame = rowFrame(tile)?.insetBy(dx: 0, dy: -Self.rowHeight) else { return false }
        let visible = contentView.bounds
        if frame.minY < visible.minY {
            scroll(toY: frame.minY)
        } else if frame.maxY > visible.maxY {
            scroll(toY: frame.maxY - visible.height)
        }
        return contentView.bounds.minY != visible.minY
    }

    func contains(_ windowPoint: NSPoint) -> Bool {
        !isHidden && bounds.contains(convert(windowPoint, from: nil))
    }

    func tile(at windowPoint: NSPoint) -> TileView? {
        guard contains(windowPoint) else { return nil }
        let index = Int(documentView!.convert(windowPoint, from: nil).y / Self.rowHeight)
        return tiles.indices.contains(index) ? tiles[index] : nil
    }

    private func scroll(toY y: CGFloat) {
        let clamped = min(max(0, y), max(0, documentView!.frame.height - contentView.bounds.height))
        guard clamped != contentView.bounds.minY else { return }
        contentView.scroll(to: CGPoint(x: 0, y: clamped))
        reflectScrolledClipView(contentView)
    }

    private func rowFrame(_ tile: TileView?) -> CGRect? {
        guard let tile, let index = tiles.firstIndex(where: { $0 === tile }) else { return nil }
        return rowFrame(index)
    }

    private func rowFrame(_ index: Int) -> CGRect {
        CGRect(x: 0, y: CGFloat(index) * Self.rowHeight, width: contentView.bounds.width, height: Self.rowHeight)
    }

    private func addMissingRows() {
        let needed = Int((contentView.bounds.height / Self.rowHeight).rounded(.up)) + 1
        while rows.count < needed {
            let row = TitlesPaneRow()
            rows.append(row)
            documentView!.addSubview(row)
        }
    }

    @objc private func showRowsInView() {
        let visible = TileLayoutTestable.visibleRows(contentView.bounds.minY, contentView.bounds.height, Self.rowHeight, tiles.count)
        for i in 0..<rows.count {
            let index = visible.lowerBound + i
            let row = rows[index % rows.count]
            if index < visible.upperBound {
                row.update(tiles[index], rowFrame(index))
            }
            assignIfDifferent(&row.isHidden, index >= visible.upperBound)
        }
    }
}

private class TitlesPaneRow: FlippedView {
    private static let iconSize = CGFloat(16)
    private static let padding = CGFloat(8)
    private let icon = LightImageLayer()
    private let mark = noAnimation { CALayer() }
    private let label = TileTitleView(font: NSFont.systemFont(ofSize: 13))

    convenience init() {
        self.init(frame: .zero)
        wantsLayer = true
        layer!.addSublayer(icon)
        mark.delegate = NoAnimationDelegate.shared
        mark.cornerRadius = 1.5
        layer!.addSublayer(mark)
        addSubview(label)
        label.usesSingleLineMode = true
        label.fixHeight()
    }

    func update(_ tile: TileView, _ newFrame: CGRect) {
        assignIfDifferent(&frame, newFrame)
        icon.updateContents(.cgImage(tile.window_?.icon), NSSize(width: Self.iconSize, height: Self.iconSize))
        icon.frame.origin = CGPoint(x: Self.padding, y: (newFrame.height - Self.iconSize) / 2)
        let color = WindowAttributes.color(tile.window_?.cgWindowId)
        mark.isHidden = color == nil
        mark.backgroundColor = color?.cgColor
        mark.frame = CGRect(x: 1, y: 5, width: 3, height: newFrame.height - 10)
        if label.stringValue != tile.fullTitle { label.stringValue = tile.fullTitle }
        if label.textColor != Appearance.fontColor { label.textColor = Appearance.fontColor }
        label.updateTruncationModeIfNeeded()
        let labelX = Self.padding + Self.iconSize + 6
        label.setWidth(newFrame.width - labelX - Self.padding)
        assignIfDifferent(&label.frame.origin, CGPoint(x: labelX, y: ((newFrame.height - label.frame.height) / 2).rounded()))
    }
}
