import Cocoa
import Carbon.HIToolbox.Events
import ShortcutRecorder

enum SearchMode {
    case off
    case editing
    case locked
}

enum SearchKeyResult {
    case handled
    case passToField
    case passToShortcuts
}

class TilesView {
    static var scrollView: ScrollView!
    static var contentView: EffectView!
    private(set) static var titlesPane: TitlesPane!
    private(set) static var sidePane: SidePane!
    /// Hovering a tile scrolls the titles to its title, and the reverse: which sides moved that way.
    private static var hoverScrolledTiles = false
    private static var hoverScrolledTitles = false
    private static var titlesPaneSearchQuery = ""
    static var searchField = NSSearchField(frame: .zero)
    static var noWindowLabel = NSTextField(labelWithString: NSLocalizedString("No Window", comment: ""))
    /// The full title of the window under the mouse, else of the selected one; the tiles truncate theirs.
    private static let selectedTitle = TileTitleView(font: Appearance.selectedTitleFont)
    private static let selectedTitleBottomPadding = CGFloat(8)
    private(set) static var searchMode: SearchMode = .off
    static var rows = [[TileView]]()
    private static var lastRowSignature = [Int]()
    private static var lastVisibleThumbnailRefreshAt: CFAbsoluteTime = 0
    private static var visibleThumbnailRefreshTimer: Timer?
    static var recycledViews = [TileView]()
    static var thumbnailsWidth = CGFloat(0.0)
    static var thumbnailsHeight = CGFloat(0.0)
    static var layoutCache = LayoutCache()
    static var thumbnailUnderLayer = TileUnderLayer()
    static var thumbnailOverView = TileOverView()
    private static var initialized = false

    static func initialize() {
        guard !initialized else { return }
        configureSearchField()
        configureNoWindowLabel()
        configureSelectedTitle()
        updateBackgroundView()
        // TODO: think about this optimization more
        (1...20).forEach { _ in TilesView.recycledViews.append(TileView()) }
        Self.updateCachedSizes()
        initialized = true
    }

    static var isSearchModeOn: Bool { searchMode != .off }
    static var isSearchEditing: Bool { searchMode == .editing }
    static var isSearchLocked: Bool { searchMode == .locked }

    static func startSearchSession(_ startInSearchMode: Bool) {
        searchField.stringValue = ""
        Windows.updateSearchQuery("")
        searchMode = startInSearchMode ? .editing : .off
        updateSearchFieldEditability()
    }

    static func endSearchSession() {
        searchField.stringValue = ""
        Windows.updateSearchQuery("")
        TilesPanel.shared.resetFrozenPosition()
        searchMode = .off
        updateSearchFieldEditability()
    }

    static func toggleSearchModeFromShortcut() {
        if searchMode == .off {
            enableSearchEditing()
        } else if searchMode == .editing {
            disableSearchMode()
        } else {
            enableSearchEditing()
        }
    }

    static func disableSearchMode() {
        guard searchMode != .off else { return }
        TilesPanel.shared.resetFrozenPosition()
        searchMode = .off
        updateSearchFieldEditability()
        searchField.stringValue = ""
        clearHover()
        Windows.updateSearchQuery("")
        App.refreshUi(true)
        focusSelectedTileIfPossible()
    }

    static func lockSearchMode() {
        if searchMode == .editing {
            searchMode = .locked
            updateSearchFieldEditability()
            focusSelectedTileIfPossible()
        } else if searchMode == .locked {
            enableSearchEditing()
        }
    }

    static func enableSearchEditing() {
        guard searchMode != .editing else {
            placeSearchCaretAtEnd()
            return
        }
        let wasOff = searchMode == .off
        searchMode = .editing
        updateSearchFieldEditability()
        App.forceDoNothingOnRelease = true
        clearHover()
        stopKeyRepeatTimers()
        if wasOff {
            App.refreshUi(true)
        }
        TilesPanel.shared.makeFirstResponder(searchField)
        placeSearchCaretAtEnd()
    }

    static func handleSearchEditingKeyDown(_ event: NSEvent) -> SearchKeyResult {
        if hasMarkedText() || ContextMenuEvents.isMenuOpen { return .passToField }
        let keyCode = event.keyCode
        if keyCode == UInt16(kVK_LeftArrow) { App.cycleSelection(.left); return .handled }
        if keyCode == UInt16(kVK_RightArrow) { App.cycleSelection(.right); return .handled }
        if keyCode == UInt16(kVK_UpArrow) { App.cycleSelection(.up); return .handled }
        if keyCode == UInt16(kVK_DownArrow) { App.cycleSelection(.down); return .handled }
        if keyCode == UInt16(kVK_Tab) { return .handled }
        if matchesShortcut(event, "cancelShortcut") ||
            matchesShortcut(event, "lockSearchShortcut") ||
            matchesShortcut(event, "focusWindowShortcut") { return .passToShortcuts }
        return .passToField
    }

    private static func configureNoWindowLabel() {
        noWindowLabel.textColor = .secondaryLabelColor
        noWindowLabel.font = .systemFont(ofSize: 13)
        noWindowLabel.alignment = .center
        noWindowLabel.isHidden = true
    }

    private static func configureSelectedTitle() {
        selectedTitle.alignment = .center
        selectedTitle.usesSingleLineMode = true
    }

    private static func configureSearchField() {
        searchField.placeholderString = NSLocalizedString("Search", comment: "")
        searchField.sendsSearchStringImmediately = true
        searchField.sendsWholeSearchString = true
        searchField.bezelStyle = .roundedBezel
        if #available(macOS 26.0, *) {
            searchField.controlSize = .extraLarge
        } else if #available(macOS 13.0, *) {
            searchField.controlSize = .large
        } else {
            searchField.controlSize = .regular
        }
        searchField.usesSingleLineMode = true
        searchField.target = Self.self
        searchField.action = #selector(Self.searchFieldChanged(_:))
        NotificationCenter.default.addObserver(forName: NSControl.textDidChangeNotification, object: searchField, queue: .main) { _ in
            updateSearchQuery(searchField.stringValue)
        }
        updateSearchFieldEditability()
    }

    @objc private static func searchFieldChanged(_ sender: NSSearchField) {
        updateSearchQuery(sender.stringValue)
    }

    private static func updateSearchQuery(_ query: String) {
        if Windows.searchQuery == query { return }
        if !query.isEmpty { UsageStats.recordSearchIfFirst() }
        clearHover()
        Windows.updateSearchQuery(query)
        stopKeyRepeatTimers()
        App.refreshUi(true)
    }

    private static func clearHover() {
        if let oldHoveredWindowIndex = Windows.hoveredWindowIndex {
            Windows.hoveredWindowIndex = nil
            TilesView.highlight(oldHoveredWindowIndex)
            TilesView.highlight(Windows.selectedWindowIndex)
        }
    }

    private static func stopKeyRepeatTimers() {
        KeyRepeatTimer.stopTimerForRepeatingKey(Preferences.indexToName("nextWindowShortcut", App.shortcutIndex))
        KeyRepeatTimer.stopTimerForRepeatingKey("previousWindowShortcut")
        HoldToCycle.stop("search")
    }

    private static func focusSelectedTileIfPossible() {
        guard Windows.selectedWindowIndex >= 0, Windows.selectedWindowIndex < TilesView.recycledViews.count else { return }
        TilesPanel.shared.makeFirstResponder(TilesView.recycledViews[Windows.selectedWindowIndex])
    }

    private static func placeSearchCaretAtEnd() {
        guard searchMode == .editing else { return }
        if TilesPanel.shared.firstResponder !== searchField.currentEditor() {
            TilesPanel.shared.makeFirstResponder(searchField)
        }
        guard let editor = searchField.currentEditor() else { return }
        let end = searchField.stringValue.utf16.count
        editor.selectedRange = NSRange(location: end, length: 0)
    }

    static func hasMarkedText() -> Bool {
        (searchField.currentEditor() as? NSTextView)?.hasMarkedText() == true
    }

    private static func matchesShortcut(_ event: NSEvent, _ shortcutId: String) -> Bool {
        guard let shortcut = ControlsTab.shortcuts[shortcutId]?.shortcut else { return false }
        if shortcut.keyCode == .none || shortcut.carbonKeyCode != UInt32(event.keyCode) { return false }
        let holdModifiers = ControlsTab.shortcuts[Preferences.indexToName("holdShortcut", App.shortcutIndex)]?.shortcut.carbonModifierFlags.cleaned() ?? 0
        let eventModifiers = cocoaToCarbonFlags(event.modifierFlags).cleaned()
        let shortcutModifiers = shortcut.carbonModifierFlags.cleaned()
        return eventModifiers == shortcutModifiers || eventModifiers == (shortcutModifiers | holdModifiers)
    }

    private static func updateSearchFieldEditability() {
        let editable = searchMode == .editing
        searchField.isEditable = editable
        searchField.isSelectable = editable
        if App.appIsBeingUsed {
            MainMenu.toggleEditMenu(editable)
        }
    }

    static func updateCachedSizes() {
        guard let firstView = TilesView.recycledViews.first else { return }
        layoutCache.labelHeight = firstView.label.cell!.cellSize.height
        let iconCellSize = firstView.statusIcons.iconCellSize
        layoutCache.iconWidth = iconCellSize.width
        layoutCache.iconHeight = iconCellSize.height
        layoutCache.comfortableReadabilityWidth = TileView.widthOfComfortableReadability()
        TileFontIconView.warmCaches(symbols: [.circledPlusSign, .circledMinusSign, .circledSlashSign, .circledNumber0, .circledNumber10, .circledStar], size: Appearance.fontHeight, color: Appearance.fontColor)
    }

    static func updateBackgroundView() {
        contentView = makeAppropriateEffectView()
        scrollView = ScrollView(TilesDocumentView(frame: .zero))
        titlesPane = TitlesPane()
        sidePane = SidePane()
        searchField.isHidden = searchMode == .off
        contentView.addSubview(searchField)
        contentView.addSubview(scrollView)
        contentView.addSubview(sidePane)
        contentView.addSubview(titlesPane)
        contentView.addSubview(noWindowLabel)
        contentView.addSubview(selectedTitle)
    }

    static func reset() {
        // it would be nicer to remove this whole "reset" logic, and instead update each component to check Appearance properties before showing
        // Maybe in some Appkit willDraw() function that triggers before drawing it
        NSScreen.updatePreferred()
        Appearance.update()
        // thumbnails are captured continuously. They will pick up the new size on the next cycle
        TilesPanel.updateMaxPossibleThumbnailSize()
        // app icons are captured once at launch; we need to manually update them if needed
        let old = TilesPanel.maxPossibleAppIconSize.width
        TilesPanel.updateMaxPossibleAppIconSize()
        if old != TilesPanel.maxPossibleAppIconSize.width {
            Applications.updateAppIcons()
        }
        updateBackgroundView()
        TilesPanel.shared.contentView = contentView
        for i in 0..<TilesView.recycledViews.count {
            TilesView.recycledViews[i] = TileView()
        }
        thumbnailUnderLayer = TileUnderLayer()
        thumbnailOverView = TileOverView()
        thumbnailOverView.scrollView = scrollView
        lastRowSignature.removeAll()
        Self.updateCachedSizes()
    }

    static func highlight(_ indexInRecycledViews: Int) {
        updateSelectedTitle()
        guard indexInRecycledViews >= 0, indexInRecycledViews < recycledViews.count else { return }
        let view = recycledViews[indexInRecycledViews]
        view.indexInRecycledViews = indexInRecycledViews
        guard view.frame != .zero else { return }
        view.drawHighlight()
        let underLayer = TilesView.thumbnailUnderLayer
        guard Windows.selectedWindowIndex >= 0, Windows.selectedWindowIndex < recycledViews.count else { return }
        let focusedView = recycledViews[Windows.selectedWindowIndex]
        let hoveredView = Windows.hoveredWindowIndex.flatMap { $0 >= 0 && $0 < recycledViews.count ? recycledViews[$0] : nil }
        let focusedViewIfShown = focusedView.frame != .zero ? focusedView : nil
        let hoveredViewIfShown = hoveredView != focusedView && hoveredView?.frame != .zero ? hoveredView : nil
        underLayer.updateHighlight(focusedView: focusedViewIfShown, hoveredView: hoveredViewIfShown)
        titlesPane.updateHighlight(focusedView: focusedViewIfShown, hoveredView: hoveredViewIfShown)
    }

    /// Scrolls to the window on both sides, but never the titles under the mouse: the title that comes
    /// under it would be hovered in turn, and so on to the end of the list.
    static func reveal(_ tile: TileView, _ fromMouse: Bool) {
        let isMouseOnTitles = fromMouse && titlesPane.contains(TilesPanel.shared.mouseLocationOutsideOfEventStream)
        let tilesMoved = scrollView.contentView.scrollToVisible(tile.frame)
        let titlesMoved = !isMouseOnTitles && titlesPane.reveal(tile)
        hoverScrolledTiles = fromMouse && (hoverScrolledTiles || (isMouseOnTitles && tilesMoved))
        hoverScrolledTitles = fromMouse && (hoverScrolledTitles || titlesMoved)
    }

    /// The mouse left the panel: a side that hover scrolled goes back to the selected window.
    static func revealSelectedAfterHover() {
        guard hoverScrolledTiles || hoverScrolledTitles else { return }
        if let tile = selectedTile() {
            if hoverScrolledTiles { scrollView.contentView.scrollToVisible(tile.frame) }
            if hoverScrolledTitles { titlesPane.reveal(tile) }
        }
        hoverScrolledTiles = false
        hoverScrolledTitles = false
    }

    private static func selectedTile() -> TileView? {
        guard Windows.selectedWindow() != nil, Windows.selectedWindowIndex < recycledViews.count else { return nil }
        return recycledViews[Windows.selectedWindowIndex]
    }

    static func nextRow(_ direction: Direction, allowWrap: Bool = true) -> [TileView]? {
        let step = direction == .down ? 1 : -1
        if let currentRow = Windows.selectedWindow()?.rowIndex {
            var nextRow = currentRow + step
            if nextRow >= rows.count {
                if allowWrap {
                    nextRow = nextRow % rows.count
                } else {
                    return nil
                }
            } else if nextRow < 0 {
                if allowWrap {
                    nextRow = rows.count + nextRow
                } else {
                    return nil
                }
            }
            if ((step > 0 && nextRow < currentRow) || (step < 0 && nextRow > currentRow)) &&
                   (ATShortcut.lastEventIsARepeat || !KeyRepeatTimer.timerIsSuspended) {
                return nil
            }
            return rows[nextRow]
        }
        return nil
    }

    static func navigateUpOrDown(_ direction: Direction, allowWrap: Bool = true) {
        guard Windows.selectedWindowIndex < TilesView.recycledViews.count else { return }
        let focusedViewFrame = TilesView.recycledViews[Windows.selectedWindowIndex].frame
        let originCenter = NSMidX(focusedViewFrame)
        guard let targetRow = nextRow(direction, allowWrap: allowWrap), !targetRow.isEmpty else { return }
        let leftSide = originCenter < Appearance.windowPadding + thumbnailsWidth * 0.5
        let leadingSide = App.shared.userInterfaceLayoutDirection == .leftToRight ? leftSide : !leftSide
        let iterable = leadingSide ? targetRow : targetRow.reversed()
        guard let targetView = iterable.first(where: {
            if App.shared.userInterfaceLayoutDirection == .leftToRight {
                return leadingSide ? NSMaxX($0.frame) > originCenter : NSMinX($0.frame) < originCenter
            }
            return leadingSide ? NSMinX($0.frame) < originCenter : NSMaxX($0.frame) > originCenter
        }) ?? iterable.last else { return }
        guard let targetIndex = TilesView.recycledViews.firstIndex(of: targetView) else { return }
        Windows.updateSelectedAndHoveredWindowIndex(targetIndex)
    }

    static func updateItemsAndLayout(_ preservedScrollOrigin: CGPoint?) {
        var widthMax = gridWidthMax()
        if Preferences.appearanceSize == .auto {
            resolveAutoSize(widthMax)
            Self.updateCachedSizes()
            widthMax = gridWidthMax()
        }
        if let (maxX, maxY, labelHeight, rowSignature) = layoutTileViews(widthMax) {
            layoutParentViews(maxX, widthMax, maxY, labelHeight)
            if Preferences.alignThumbnails == .center {
                centerRows(TilesView.thumbnailsWidth)
            }
            if rowSignature != lastRowSignature {
                for row in rows {
                    for (j, view) in row.enumerated() {
                        view.numberOfViewsInRow = row.count
                        view.isFirstInRow = j == 0
                        view.isLastInRow = j == row.count - 1
                        view.indexInRow = j
                    }
                }
                lastRowSignature = rowSignature
            }
            updateTitlesPane(preservedScrollOrigin != nil)
            highlightStartView()
            if let preservedScrollOrigin {
                restoreScrollOrigin(preservedScrollOrigin)
            }
        }
    }

    /// The titles pane's width comes out of the grid, not out of the tiles: they keep their size, with fewer per row.
    private static func gridWidthMax() -> CGFloat {
        let panelWidthMax = NSScreen.preferred.frame.width * 0.97 - Appearance.windowPadding * 2
        return TileLayoutTestable.gridWidth(TilesPanel.maxThumbnailsWidth().rounded(), panelWidthMax: panelWidthMax, sideWidth: titlesPaneReservedWidth())
    }

    /// Whether a filter is said on screen: without the pane, one would hide windows and not say so.
    static func showsFilter() -> Bool {
        showsTitlesPane() && !RuntimeFlags.windowColorAttribute.isEmpty
    }

    private static func showsTitlesPane() -> Bool {
        RuntimeFlags.showTitlesPane && Preferences.appearanceStyle == .thumbnails
    }

    private static func titlesPaneReservedWidth() -> CGFloat {
        guard showsTitlesPane() else { return 0 }
        return min(CGFloat(RuntimeFlags.titlesPaneWidth), (NSScreen.preferred.frame.width * 0.3).rounded()) + TitlesPane.gap
    }

    /// From the laid out tiles, so the titles have the same order and the same search results.
    /// A refresh keeps the scroll position, unless the search changed the list.
    private static func updateTitlesPane(_ keepScrollPosition: Bool) {
        titlesPane.isHidden = !showsTitlesPane()
        sidePane.isHidden = titlesPane.isHidden
        guard !titlesPane.isHidden else { return }
        let grid = scrollView.frame
        let tiles = Array(rows.joined())
        let column = CGRect(x: grid.maxX + TitlesPane.gap, y: grid.minY, width: titlesPaneReservedWidth() - TitlesPane.gap, height: grid.height)
        titlesPane.update(tiles, sidePane.update(column, titlesHeight: CGFloat(tiles.count) * TitlesPane.rowHeight))
        let searchChanged = titlesPaneSearchQuery != Windows.searchQuery
        titlesPaneSearchQuery = Windows.searchQuery
        guard !keepScrollPosition || searchChanged, let tile = selectedTile() else { return }
        titlesPane.reveal(tile)
    }

    static func currentScrollOrigin() -> CGPoint {
        return scrollView.contentView.bounds.origin
    }

    private static func restoreScrollOrigin(_ scrollOrigin: CGPoint) {
        guard let documentView = scrollView.documentView else { return }
        let visibleSize = scrollView.contentView.bounds.size
        let documentSize = documentView.frame.size
        let maxX = max(0, documentSize.width - visibleSize.width)
        let maxY = max(0, documentSize.height - visibleSize.height)
        let clampedOrigin = CGPoint(x: min(max(0, scrollOrigin.x), maxX), y: min(max(0, scrollOrigin.y), maxY))
        scrollView.contentView.scroll(to: clampedOrigin)
        scrollView.reflectScrolledClipView(scrollView.contentView)
    }

    private static func resolveAutoSize(_ widthMax: CGFloat) {
        let searchReservedHeight: CGFloat = searchMode == .off ? 0 : searchBarHeight() + 10
        let heightMax = max(0, TilesPanel.maxThumbnailsHeight() - searchReservedHeight)
        for size in [AppearanceSizePreference.large, .medium, .small] {
            Appearance.applySize(size)
            Self.updateCachedSizes()
            let maxY = dryRunLayoutTileViews(widthMax)
            if size == .small || maxY <= heightMax { return }
        }
    }

    /// Grid height at the current size, computed from each window's tile width without updating the tile views.
    private static func dryRunLayoutTileViews(_ widthMax: CGFloat) -> CGFloat {
        let height = TileView.height(layoutCache.labelHeight)
        let widths = Windows.list.prefix(recycledViews.count).map { Windows.shouldDisplay($0) ? TileView.width($0) : nil }
        updateFirstTileForCachedSizes(height)
        let isLeftToRight = App.shared.userInterfaceLayoutDirection == .leftToRight
        return TileLayoutTestable.packedHeight(widths, tileHeight: height, padding: Appearance.interCellPadding, widthMax: widthMax, leftToRight: isLeftToRight)
    }

    /// `updateCachedSizes` measures the first tile, so it gets this size's content, as the full pass that the dry run replaced gave it.
    private static func updateFirstTileForCachedSizes(_ height: CGFloat) {
        guard let view = recycledViews.first, let window = Windows.list.first else { return }
        guard Windows.shouldDisplay(window) else {
            view.frame = .zero
            return
        }
        view.updateRecycledCellWithNewContent(window, 0, height)
    }

    private static func layoutTileViews(_ widthMax: CGFloat) -> (CGFloat, CGFloat, CGFloat, [Int])? {
        let labelHeight = Self.layoutCache.labelHeight
        let height = TileView.height(labelHeight)
        let isLeftToRight = App.shared.userInterfaceLayoutDirection == .leftToRight
        let startingX = isLeftToRight ? Appearance.interCellPadding : widthMax - Appearance.interCellPadding
        var currentX = startingX
        var currentY = Appearance.interCellPadding
        var maxX = CGFloat(0)
        var maxY = currentY + height + Appearance.interCellPadding
        var newViews = [TileView]()
        var rowSignature = [Int]()
        rows.removeAll(keepingCapacity: true)
        rows.append([TileView]())
        var index = 0
        while index < TilesView.recycledViews.count {
            guard App.appIsBeingUsed else { return nil }
            defer { index = index + 1 }
            let view = TilesView.recycledViews[index]
            if index < Windows.list.count {
                let window = Windows.list[index]
                guard Windows.shouldDisplay(window) else {
                    view.frame = .zero
                    continue
                }
                view.updateRecycledCellWithNewContent(window, index, height)
                let width = view.frame.size.width
                let projectedX = projectedWidth(currentX, width).rounded(.down)
                if needNewLine(projectedX, widthMax) {
                    currentX = startingX
                    currentY = (currentY + height + Appearance.interCellPadding).rounded(.down)
                    view.frame.origin = CGPoint(x: localizedCurrentX(currentX, width), y: currentY)
                    currentX = projectedWidth(currentX, width).rounded(.down)
                    maxY = max(currentY + height + Appearance.interCellPadding, maxY)
                    rows.append([TileView]())
                } else {
                    view.frame.origin = CGPoint(x: localizedCurrentX(currentX, width), y: currentY)
                    currentX = projectedX
                    maxX = max(isLeftToRight ? currentX : widthMax - currentX, maxX)
                }
                rows[rows.count - 1].append(view)
                newViews.append(view)
                rowSignature.append(index)
                window.rowIndex = rows.count - 1
            } else {
                // release images and stale window references from unused recycledViews; they take lots of RAM
                view.thumbnail.releaseImage()
                view.appIcon.releaseImage()
                view.window_ = nil
            }
        }
        scrollView.documentView!.subviews = newViews
        scrollView.documentView!.addSubview(thumbnailOverView)
        thumbnailOverView.scrollView = scrollView
        let docLayer = scrollView.documentView!.layer!
        if thumbnailUnderLayer.superlayer !== docLayer {
            docLayer.insertSublayer(thumbnailUnderLayer, at: 0)
        }
        return (maxX, maxY, labelHeight, rowSignature)
    }

    private static func needNewLine(_ projectedX: CGFloat, _ widthMax: CGFloat) -> Bool {
        TileLayoutTestable.overflows(projectedX, widthMax, App.shared.userInterfaceLayoutDirection == .leftToRight)
    }

    private static func projectedWidth(_ currentX: CGFloat, _ width: CGFloat) -> CGFloat {
        TileLayoutTestable.projected(currentX, width, Appearance.interCellPadding, App.shared.userInterfaceLayoutDirection == .leftToRight)
    }

    private static func localizedCurrentX(_ currentX: CGFloat, _ width: CGFloat) -> CGFloat {
        App.shared.userInterfaceLayoutDirection == .leftToRight ? currentX : currentX - width
    }

    private static func layoutParentViews(_ maxX: CGFloat, _ widthMax: CGFloat, _ maxY: CGFloat, _ labelHeight: CGFloat) {
        let searchBarHeight = searchBarHeight()
        let searchBottomPadding = CGFloat(10)
        let searchReservedHeight = searchMode == .off ? 0 : searchBarHeight + searchBottomPadding
        let heightMax = max(0, TilesPanel.maxThumbnailsHeight() - searchReservedHeight)
        let minSearchWidth = min(widthMax, 320)
        let minWidth = min(widthMax, 320)
        TilesView.thumbnailsWidth = max(min(maxX, widthMax), min(selectedTitleMinWidth() - titlesPaneReservedWidth(), widthMax), searchMode == .off ? (maxX == 0 ? minWidth : 0) : minWidth)
        TilesView.thumbnailsHeight = min(maxY, heightMax)
        if showsTitlesPane() {
            // Always full size: the pane shows other groups and Desktops, with more windows than this one may have, and
            // what is under the pointer there must stay under it.
            TilesView.thumbnailsWidth = widthMax
            TilesView.thumbnailsHeight = heightMax
        }
        let appIconsBottomViewportPadding = appIconsBottomViewportPadding(maxY, heightMax, labelHeight)
        let contentWidth = TilesView.thumbnailsWidth + titlesPaneReservedWidth()
        let frameWidth = contentWidth + Appearance.windowPadding * 2
        // the selected title makes the panel taller instead of taking height from the tiles: a full grid already
        // uses all of `heightMax`, so it would get a scrollbar, or a smaller size in auto
        var frameHeight = TilesView.thumbnailsHeight + Appearance.windowPadding * 2 + searchReservedHeight + selectedTitleReservedHeight()
        let originX = Appearance.windowPadding
        var originY = Appearance.windowPadding
        if Preferences.appearanceStyle == .appIcons {
            // If there is title under the icon on the last line, the height of the title needs to be subtracted.
            frameHeight = frameHeight - Appearance.intraCellPadding - labelHeight
            originY = originY - Appearance.intraCellPadding - labelHeight
        }
        contentView.frame.size = NSSize(width: frameWidth, height: frameHeight)
        let scrollHeight = max(0, TilesView.thumbnailsHeight - appIconsBottomViewportPadding * 2)
        scrollView.frame.size = NSSize(width: TilesView.thumbnailsWidth, height: scrollHeight)
        scrollView.frame.origin = CGPoint(x: originX, y: originY + appIconsBottomViewportPadding * 2)
        scrollView.contentView.frame.size = scrollView.frame.size
        layoutSelectedTitle(contentWidth)
        searchField.isHidden = searchMode == .off
        if searchMode != .off {
            let searchWidth = minSearchWidth
            searchField.frame.size = NSSize(width: searchWidth, height: searchBarHeight)
            let searchX = originX + (contentWidth - searchWidth) * 0.5
            searchField.frame.origin = CGPoint(x: searchX, y: frameHeight - Appearance.windowPadding - searchBarHeight)
        }
        if App.shared.userInterfaceLayoutDirection == .rightToLeft {
            let croppedWidth = max(0, TilesView.thumbnailsWidth - maxX)
            scrollView.documentView!.subviews.forEach { $0.frame.origin.x -= croppedWidth }
        }
        // as wide as the viewport: tiles centered in a panel wider than the grid must stay inside, to be drawn and clicked
        scrollView.documentView!.frame.size = NSSize(width: max(maxX, TilesView.thumbnailsWidth), height: max(maxY, scrollHeight))
        let docSize = scrollView.documentView!.frame.size
        thumbnailOverView.frame = CGRect(origin: .zero, size: docSize)
        thumbnailUnderLayer.frame = CGRect(origin: .zero, size: docSize)
        let isEmpty = maxX == 0
        noWindowLabel.isHidden = !isEmpty
        if isEmpty {
            noWindowLabel.sizeToFit()
            let labelX = originX + (TilesView.thumbnailsWidth - noWindowLabel.frame.width) * 0.5
            let labelY = scrollView.frame.origin.y + (scrollView.frame.height - noWindowLabel.frame.height) * 0.5
            noWindowLabel.frame.origin = CGPoint(x: labelX, y: labelY)
        }
    }

    /// App icons already shows the selected window's title, under its icon.
    private static func showsSelectedTitle() -> Bool {
        RuntimeFlags.showSelectedWindowTitle && Preferences.appearanceStyle != .appIcons
    }

    static func updateSelectedTitle() {
        let title = sidePane?.hoveredHelp ?? (Windows.hoveredWindow() ?? Windows.selectedWindow()).map { TileView.title($0) } ?? ""
        guard selectedTitle.stringValue != title else { return }
        selectedTitle.stringValue = title
    }

    private static func layoutSelectedTitle(_ width: CGFloat) {
        selectedTitle.isHidden = !showsSelectedTitle()
        guard !selectedTitle.isHidden else { return }
        if selectedTitle.font != Appearance.selectedTitleFont { selectedTitle.font = Appearance.selectedTitleFont }
        if selectedTitle.textColor != Appearance.fontColor { selectedTitle.textColor = Appearance.fontColor }
        selectedTitle.updateTruncationModeIfNeeded()
        selectedTitle.frame = CGRect(x: scrollView.frame.minX, y: scrollView.frame.maxY + selectedTitleBottomPadding, width: width, height: selectedTitleHeight())
    }

    /// From the font, not from the text: a title with taller fallback glyphs (emoji, CJK) must not resize the panel.
    private static func selectedTitleHeight() -> CGFloat {
        let font = Appearance.selectedTitleFont
        return ceil(font.ascender - font.descender + font.leading) + 2
    }

    private static func selectedTitleReservedHeight() -> CGFloat {
        showsSelectedTitle() ? selectedTitleHeight() + selectedTitleBottomPadding : 0
    }

    /// Room for the longest title in the panel, so that few or narrow tiles don't truncate it, and the panel keeps
    /// its width while the selection moves. The steps absorb small title changes (e.g. a spinner character).
    private static func selectedTitleMinWidth() -> CGFloat {
        guard showsSelectedTitle(), let widest = rows.joined().max(by: { $0.fullTitleWidth < $1.fullTitleWidth }) else { return 0 }
        let width = (widest.fullTitle as NSString).size(withAttributes: [.font: Appearance.selectedTitleFont]).width
        return ((width + 20) / 50).rounded(.up) * 50
    }

    private static func searchBarHeight() -> CGFloat {
        let fitting = searchField.fittingSize.height
        if fitting > 0 {
            return ceil(fitting)
        }
        return ceil(searchField.cell?.cellSize.height ?? 30)
    }

    private static func appIconsBottomViewportPadding(_ maxY: CGFloat, _ heightMax: CGFloat, _ labelHeight: CGFloat) -> CGFloat {
        guard Preferences.appearanceStyle == .appIcons, maxY > heightMax else { return 0 }
        return max(0, Appearance.windowPadding - labelHeight)
    }

    static func centerRows(_ maxX: CGFloat) {
        for row in rows where !row.isEmpty {
            guard App.appIsBeingUsed else { return }
            let rowWidth = Appearance.interCellPadding + row.reduce(CGFloat(0)) { $0 + $1.frame.size.width + Appearance.interCellPadding }
            let offset = ((maxX - rowWidth) / 2).rounded()
            if offset > 0 {
                for view in row {
                    view.frame.origin.x += App.shared.userInterfaceLayoutDirection == .leftToRight ? offset : -offset
                }
            }
        }
    }

    private static func highlightStartView() {
        if Windows.selectedWindow() != nil {
            TilesView.highlight(Windows.selectedWindowIndex)
        } else {
            updateSelectedTitle()
            thumbnailUnderLayer.updateHighlight(focusedView: nil, hoveredView: nil)
            titlesPane.updateHighlight(focusedView: nil, hoveredView: nil)
            thumbnailOverView.hideWindowControls()
        }
        if let hoveredWindowIndex = Windows.hoveredWindowIndex,
           hoveredWindowIndex >= 0,
           hoveredWindowIndex < Windows.list.count,
           Windows.shouldDisplay(Windows.list[hoveredWindowIndex]) {
            TilesView.highlight(hoveredWindowIndex)
            if thumbnailOverView.isShowingWindowControls {
                thumbnailOverView.showWindowControls(for: TilesView.recycledViews[hoveredWindowIndex])
            }
        } else {
            thumbnailOverView.hideWindowControls()
        }
    }

    static func clearNeedsLayout() {
        var views = [NSView]()
        if let contentView { views.append(contentView as NSView) }
        views.append(searchField)
        views.append(noWindowLabel)
        if let scrollView {
            views.append(scrollView)
            views.append(scrollView.contentView)
            if let documentView = scrollView.documentView { views.append(documentView) }
        }
        for view in views {
            view.needsLayout = false
            view.needsDisplay = false
            view.needsUpdateConstraints = false
        }
    }

    /// The windows whose tiles are in view, or about to be with a little scrolling.
    static func windowsInView(limit: Int = 48) -> [Window] {
        var candidates = [Window]()
        var seen = Set<CGWindowID>()
        func consider(_ window: Window?) {
            guard let window,
                  !window.isWindowlessApp,
                  let wid = window.cgWindowId,
                  !seen.contains(wid),
                  Windows.shouldDisplay(window) else { return }
            seen.insert(wid)
            candidates.append(window)
        }
        let visibleRect = scrollView.contentView.bounds.insetBy(dx: 0, dy: -max(80, TileView.height(layoutCache.labelHeight)))
        for view in recycledViews where view.frame.intersects(visibleRect) {
            consider(view.window_)
        }
        if candidates.isEmpty {
            for window in Windows.list {
                consider(window)
                if candidates.count >= limit { break }
            }
        }
        return candidates
    }

    static func visibleWindowsForThumbnailRefresh(limit: Int = 48) -> [Window] {
        let candidates = windowsInView(limit: limit)
        let seen = Set(candidates.compactMap { $0.cgWindowId })
        let selected = Windows.selectedWindow()
        // Cap the per-tick burst. Re-capturing every visible thumbnail each tick
        // hands the 2-wide screenshots queue a big batch of CGSHWCaptureWindowList
        // calls that contend with the main thread for the WindowServer connection;
        // under WindowServer load that stalls the main runloop enough to time out
        // the click event tap and drop clicks. Refresh only the stalest few each
        // tick (always including the selected and source windows) — coverage rotates across
        // ticks, but the instantaneous spike stays small. Tunable via
        // `visibleThumbnailRefreshMaxPerTick` (default 16).
        let maxPerTick = max(1, UserDefaults.standard.object(forKey: "visibleThumbnailRefreshMaxPerTick") as? Int ?? 16)
        // The selected window and the window being left go first (the 2-wide capture
        // queue may not get further before the panel closes). The source changed most
        // recently, and with "Capture windows in the background" off nothing else
        // refreshes it: the session-source capture is skipped and the stalest-first
        // rotation passed over it (2026-10-11 13:28: a session leaving Edge Beta
        // left its tile 8 minutes stale).
        let source = App.sessionSourceWid.flatMap { wid in Windows.list.first { $0.cgWindowId == wid } }
        let priority = [selected, source].compactMap { $0 }.filter { $0.cgWindowId.map(seen.contains) ?? false }
        let rest: [Window]
        if candidates.count > maxPerTick {
            let cache = ThumbnailCache.shared
            rest = candidates
                .map { (window: $0, updatedAt: cache.lastUpdatedAt(wid: $0.cgWindowId ?? 0)) }
                .sorted { $0.updatedAt < $1.updatedAt }
                .map { $0.window }
        } else {
            rest = candidates
        }
        var result = [Window]()
        var added = Set<CGWindowID>()
        for window in priority + rest {
            guard result.count < maxPerTick else { break }
            if let wid = window.cgWindowId, added.insert(wid).inserted {
                result.append(window)
            }
        }
        return result
    }

    static func refreshVisibleThumbnailsIfNeeded(_ reason: String, force: Bool = false) {
        guard App.appIsBeingUsed else { return }
        let now = CFAbsoluteTimeGetCurrent()
        guard force || now - lastVisibleThumbnailRefreshAt > 0.35 else { return }
        lastVisibleThumbnailRefreshAt = now
        let windows = visibleWindowsForThumbnailRefresh()
        guard !windows.isEmpty else { return }
        Diagnostics.log("CAPTURE", "visible thumbnail refresh reason=\(reason) count=\(windows.count)")
        Windows.refreshThumbnailsAsync(windows, .refreshVisibleThumbnailsAfterShowUi)
    }

    /// Opening the switcher captures every window, unless another app captures the screen (`ScreenCaptureGuard`): then the
    /// tiles still waiting for their turn, and those that a filter, a search, a scroll or a Desktop's preview brings into
    /// view, are asked about again while the switcher is open. Each is captured once per opening.
    private static func refreshTilesStillOld() {
        guard App.appIsBeingUsed, ScreenCaptureGuard.shared.isActive else { return }
        Windows.refreshThumbnailsAsync(windowsInView(), .refreshVisibleThumbnailsAfterShowUi)
    }

    static func startVisibleThumbnailRefreshTimer() {
        stopVisibleThumbnailRefreshTimer()
        if ScreenCaptureGuard.shared.isActive {
            let timer = Timer(timeInterval: 0.5, repeats: true) { _ in refreshTilesStillOld() }
            visibleThumbnailRefreshTimer = timer
            RunLoop.main.add(timer, forMode: .common)
            return
        }
        // The periodic in-panel refresh fires a batch of CGSHWCaptureWindowList
        // calls that contend with the main thread for the WindowServer connection;
        // under load that stalls the main runloop long enough for the click event
        // tap to time out and DROP the click (observed: a "visible thumbnail
        // refresh reason=timer" immediately followed by CTAPDISABLE-by-TIMEOUT,
        // dropping a click on the tile the user was aiming at). It only keeps
        // already-shown thumbnails live — on-show capture already populates them —
        // so default it OFF: reliable clicks beat slightly-fresher tiles. Re-enable
        // with `defaults write … inPanelPeriodicThumbnailRefresh -bool true`.
        guard UserDefaults.standard.object(forKey: "inPanelPeriodicThumbnailRefresh") as? Bool ?? false else {
            Diagnostics.log("CAPTURE", "in-panel periodic thumbnail refresh DISABLED (prevents click-dropping main-thread stalls)")
            return
        }
        let interval = TimeInterval(max(500, RuntimeFlags.visibleThumbnailRefreshIntervalMs)) / 1000
        let timer = Timer(timeInterval: interval, repeats: true) { _ in refreshVisibleThumbnailsIfNeeded("timer") }
        visibleThumbnailRefreshTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    static func stopVisibleThumbnailRefreshTimer() {
        visibleThumbnailRefreshTimer?.invalidate()
        visibleThumbnailRefreshTimer = nil
    }

    struct LayoutCache {
        var labelHeight = CGFloat(0)
        var iconWidth = CGFloat(0)
        var iconHeight = CGFloat(0)
        var comfortableReadabilityWidth: CGFloat?
    }

    
}

class ScrollView: NSScrollView {
    // overriding scrollWheel() turns this false; we force it to be true to enable responsive scrolling
    override class var isCompatibleWithResponsiveScrolling: Bool { true }

    var isCurrentlyScrolling = false

    init(_ documentView: NSView) {
        super.init(frame: .zero)
        self.documentView = documentView
        documentView.wantsLayer = true
        drawsBackground = false
        hasVerticalScroller = true
        verticalScrollElasticity = .none
        scrollerStyle = .overlay
        scrollerKnobStyle = .light
        horizontalScrollElasticity = .none
        usesPredominantAxisScrolling = true
        observeScrollingEvents()
    }

    required init?(coder: NSCoder) {
        fatalError("Class only supports programmatic initialization")
    }

    private func observeScrollingEvents() {
        NotificationCenter.default.addObserver(self, selector: #selector(scrollingStarted), name: NSScrollView.willStartLiveScrollNotification, object: self)
        NotificationCenter.default.addObserver(self, selector: #selector(scrollingEnded), name: NSScrollView.didEndLiveScrollNotification, object: self)
    }

    func afterScroll(_ reason: String, force: Bool = false) {
        TilesView.refreshVisibleThumbnailsIfNeeded(reason, force: force)
    }

    @objc private func scrollingStarted() {
        isCurrentlyScrolling = true
        App.noteInputCaptureActivity("scroll-start")
    }

    @objc private func scrollingEnded() {
        isCurrentlyScrolling = false
        App.noteInputCaptureActivity("scroll-end")
        afterScroll("scroll-end", force: true)
    }

    /// holding shift and using the scrolling wheel will generate a horizontal movement
    /// shift can be part of shortcuts so we force shift scrolls to be vertical
    override func scrollWheel(with event: NSEvent) {
        App.noteInputCaptureActivity("scroll-wheel")
        if event.modifierFlags.contains(.shift) && event.scrollingDeltaY == 0 {
            let cgEvent = event.cgEvent!
            cgEvent.setDoubleValueField(.scrollWheelEventDeltaAxis1, value: cgEvent.getDoubleValueField(.scrollWheelEventDeltaAxis2))
            cgEvent.setDoubleValueField(.scrollWheelEventDeltaAxis2, value: 0)
            super.scrollWheel(with: NSEvent(cgEvent: cgEvent)!)
        } else {
            super.scrollWheel(with: event)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(60)) { [weak self] in
            self?.afterScroll("scroll-wheel")
        }
    }
}

class TilesDocumentView: FlippedView {
    private static let dragAndDropTimerDelay = TimeInterval(2)
    private static let dragAndDropTimerResetDistance = CGFloat(5)

    private weak var dragTarget: TileView?
    private var lastDragLocation: NSPoint?
    private var timerResetLocation: NSPoint?
    private var dragAndDropTimer: Timer?

    override func wantsPeriodicDraggingUpdates() -> Bool { false }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        // we only handle URLs (i.e. not text, image, or other draggable things)
        registerForDraggedTypes([NSPasteboard.PasteboardType(kUTTypeURL as String)])
    }

    required init?(coder: NSCoder) {
        fatalError("Class only supports programmatic initialization")
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        let location = sender.draggingLocation
        lastDragLocation = location
        return dragOperation(location)
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        let location = sender.draggingLocation
        if location != lastDragLocation { lastDragLocation = location }
        return dragOperation(location)
    }

    override func draggingExited(_ sender: NSDraggingInfo?) {
        resetDraggingState(true)
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        defer { resetDraggingState(false) }
        guard let target = targetView(sender.draggingLocation) ?? dragTarget,
              let window = target.window_,
              let appUrl = window.application.bundleURL else { return false }
        guard let urls = sender.draggingPasteboard.readObjects(forClasses: [NSURL.self]) as? [URL],
              !urls.isEmpty else { return false }
        let open = try? NSWorkspace.shared.open(urls, withApplicationAt: appUrl, options: [], configuration: [:])
        if open != nil { App.hideUi() }
        return open != nil
    }

    override func concludeDragOperation(_ sender: NSDraggingInfo?) {
        resetDraggingState(false)
    }

    private func dragOperation(_ location: NSPoint) -> NSDragOperation {
        guard let target = targetView(location) else {
            resetDraggingState(true)
            return []
        }
        if let window, CursorEvents.isAllowedToReactToPointerMovement(window.convertPoint(toScreen: location)) {
            if dragTarget !== target {
                dragTarget = target
                restartDraggingTimer(location)
            } else if shouldRestartDraggingTimer(location) {
                restartDraggingTimer(location)
            }
            target.mouseMovedCallback()
        }
        return .link
    }

    private func shouldRestartDraggingTimer(_ location: NSPoint) -> Bool {
        guard let timerResetLocation else { return true }
        return hypot(location.x - timerResetLocation.x, location.y - timerResetLocation.y) >= Self.dragAndDropTimerResetDistance
    }

    private func restartDraggingTimer(_ location: NSPoint) {
        timerResetLocation = location
        dragAndDropTimer?.invalidate()
        dragAndDropTimer = Timer(timeInterval: Self.dragAndDropTimerDelay, repeats: false, block: { [weak self] _ in
            guard let self, let dragTarget = self.dragTarget else { return }
            dragTarget.mouseUpCallback()
        })
        dragAndDropTimer?.tolerance = 0.2
        if let dragAndDropTimer { RunLoop.main.add(dragAndDropTimer, forMode: .common) }
    }

    func cancelDraggingTimer() {
        dragAndDropTimer?.invalidate()
        dragAndDropTimer = nil
    }

    private func resetDraggingState(_ resetHoveredWindow: Bool) {
        lastDragLocation = nil
        dragTarget = nil
        timerResetLocation = nil
        dragAndDropTimer?.invalidate()
        dragAndDropTimer = nil
        if resetHoveredWindow { TilesView.thumbnailOverView.resetHoveredWindow() }
    }

    private func targetView(_ location: NSPoint) -> TileView? {
        let overlay = TilesView.thumbnailOverView
        return overlay.findTarget(overlay.convert(location, from: nil))
    }
}

class FlippedView: NSView {
    override var isFlipped: Bool { true }
    // Prevent AppKit from recursively marking all NSControl subviews as needsDisplay during makeKeyAndOrderFront
    // Titles, Icons, and Traffic Icons would otherwise take lots of resource to update
    // We update everything explicitly, so this can be disabled
    @objc func _windowChangedKeyState() {}
}


enum Direction {
    case right
    case left
    case leading
    case trailing
    case up
    case down

    func step() -> Int {
        if self == .left {
            return App.shared.userInterfaceLayoutDirection == .leftToRight ? -1 : 1
        } else if self == .right {
            return App.shared.userInterfaceLayoutDirection == .leftToRight ? 1 : -1
        }
        return self == .leading ? 1 : -1
    }
}
