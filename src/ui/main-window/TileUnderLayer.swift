import Cocoa

class TileUnderLayer: CALayer {
    let focusedLayer = noAnimation { CALayer() }
    let hoveredLayer = noAnimation { CALayer() }

    override init() {
        super.init()
        delegate = NoAnimationDelegate.shared
        for highlightLayer in [focusedLayer, hoveredLayer] {
            highlightLayer.isHidden = true
            addSublayer(highlightLayer)
        }
    }

    required init?(coder: NSCoder) { fatalError() }

    func updateHighlight(focusedView: TileView?, hoveredView: TileView?) {
        updateHighlight(focusedRect: highlightRect(focusedView), hoveredRect: highlightRect(hoveredView),
            cornerRadius: Appearance.cellCornerRadius, borderWidth: Appearance.highlightBorderWidth)
    }

    func updateHighlight(focusedRect: CGRect?, hoveredRect: CGRect?, cornerRadius: CGFloat, borderWidth: CGFloat) {
        updateLayer(focusedLayer, focusedRect, cornerRadius, borderWidth, isFocused: true)
        updateLayer(hoveredLayer, hoveredRect, cornerRadius, borderWidth, isFocused: false)
    }

    private func highlightRect(_ view: TileView?) -> CGRect? {
        guard let view, view.frame != .zero else { return nil }
        return view.highlightFrame.offsetBy(dx: view.frame.origin.x, dy: view.frame.origin.y)
    }

    private func updateLayer(_ highlightLayer: CALayer, _ rect: CGRect?, _ cornerRadius: CGFloat, _ borderWidth: CGFloat, isFocused: Bool) {
        guard let rect else {
            highlightLayer.isHidden = true
            return
        }
        highlightLayer.frame = rect
        highlightLayer.cornerRadius = cornerRadius
        highlightLayer.backgroundColor = (isFocused
            ? Appearance.highlightFocusedBackgroundColor
            : Appearance.highlightHoveredBackgroundColor).cgColor
        highlightLayer.borderColor = (isFocused
            ? Appearance.highlightFocusedBorderColor
            : Appearance.highlightHoveredBorderColor).cgColor
        highlightLayer.borderWidth = borderWidth
        highlightLayer.isHidden = false
    }
}
