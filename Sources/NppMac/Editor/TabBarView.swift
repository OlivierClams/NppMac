import AppKit

protocol TabBarDelegate: AnyObject {
    func tabBar(_ tabBar: TabBarView, didSelect index: Int)
    func tabBar(_ tabBar: TabBarView, didClose index: Int)
    func tabBarDidRequestNewTab(_ tabBar: TabBarView)
    func tabBar(_ tabBar: TabBarView, didDropFiles urls: [URL])
}

final class TabBarView: NSView {

    weak var delegate: TabBarDelegate?
    var tabs: [(title: String, dirty: Bool)] = [] { didSet { needsDisplay = true } }
    var selectedIndex: Int = 0 { didSet { needsDisplay = true } }

    private var hoverIndex: Int?
    private var hoverClose = false
    private var hoverNewTab = false
    private var trackingArea: NSTrackingArea?

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { false }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        translatesAutoresizingMaskIntoConstraints = false
        registerForDraggedTypes([.fileURL])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea { removeTrackingArea(trackingArea) }
        let area = NSTrackingArea(rect: bounds,
                                  options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
                                  owner: self, userInfo: nil)
        addTrackingArea(area)
        trackingArea = area
    }

    // MARK: - Geometry

    private let tabHeight: CGFloat = 29
    private let tabTop: CGFloat = 5
    private let tabSpacing: CGFloat = 3
    private let leftInset: CGFloat = 6
    private let closeSize: CGFloat = 16

    private var titleFont: NSFont { .systemFont(ofSize: 12, weight: .regular) }
    private var activeTitleFont: NSFont { .systemFont(ofSize: 12, weight: .medium) }

    private struct TabLayout {
        var index: Int
        var frame: NSRect
        var closeRect: NSRect
    }

    private func computeLayout() -> ([TabLayout], NSRect) {
        var layouts: [TabLayout] = []
        var x = leftInset
        let maxWidth: CGFloat = 230
        let minWidth: CGFloat = 96
        for (index, tab) in tabs.enumerated() {
            let font = index == selectedIndex ? activeTitleFont : titleFont
            let textWidth = (tab.title as NSString).size(withAttributes: [.font: font]).width
            let width = min(maxWidth, max(minWidth, textWidth + 58))
            let frame = NSRect(x: x, y: tabTop, width: width, height: tabHeight)
            let closeRect = NSRect(x: frame.maxX - 24, y: frame.minY + (tabHeight - closeSize) / 2,
                                   width: closeSize, height: closeSize)
            layouts.append(TabLayout(index: index, frame: frame, closeRect: closeRect))
            x += width + tabSpacing
        }
        let newRect = NSRect(x: x + 2, y: tabTop + 2, width: 25, height: tabHeight - 4)
        return (layouts, newRect)
    }

    // MARK: - Drawing

    override func draw(_ dirtyRect: NSRect) {
        Theme.tabBarBackground.setFill()
        bounds.fill()

        let (layouts, newRect) = computeLayout()
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byTruncatingTail

        for layout in layouts {
            let tab = tabs[layout.index]
            let isSelected = layout.index == selectedIndex
            let isHovered = layout.index == hoverIndex

            let path = NSBezierPath(roundedRect: layout.frame, xRadius: 6, yRadius: 6)
            if isSelected {
                Theme.tabActive.setFill()
                path.fill()
                // Accent bar on top of the active tab
                Theme.accent.setFill()
                let bar = NSRect(x: layout.frame.minX + 10, y: layout.frame.minY, width: layout.frame.width - 20, height: 2)
                NSBezierPath(roundedRect: bar, xRadius: 1, yRadius: 1).fill()
            } else if isHovered {
                Theme.tabHover.setFill()
                path.fill()
            } else {
                Theme.tabInactive.setFill()
                path.fill()
            }

            let titleColor = isSelected ? Theme.tabActiveText : Theme.tabText
            let font = isSelected ? activeTitleFont : titleFont
            let textLeft = layout.frame.minX + 12
            let textRight = layout.closeRect.minX - (tab.dirty ? 16 : 4)
            let textRect = NSRect(x: textLeft, y: layout.frame.midY - 9, width: max(0, textRight - textLeft), height: 18)
            (tab.title as NSString).draw(with: textRect,
                                         options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine],
                                         attributes: [.font: font, .foregroundColor: titleColor, .paragraphStyle: paragraph])

            if tab.dirty {
                let dot = "●" as NSString
                let dotAttrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 8), .foregroundColor: Theme.tabDirty]
                let size = dot.size(withAttributes: dotAttrs)
                dot.draw(at: NSPoint(x: layout.closeRect.minX - size.width - 3, y: layout.frame.midY - size.height / 2 + 1),
                         withAttributes: dotAttrs)
            }

            // Close button
            let closeHovered = isHovered && hoverClose && hoverIndex == layout.index
            if closeHovered {
                Theme.tabText.withAlphaComponent(0.18).setFill()
                NSBezierPath(ovalIn: layout.closeRect).fill()
            }
            let closeString = "✕" as NSString
            let closeAttrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 9, weight: .semibold),
                .foregroundColor: isSelected || closeHovered ? Theme.tabActiveText.withAlphaComponent(0.8) : Theme.tabText.withAlphaComponent(0.6)
            ]
            let closeSize = closeString.size(withAttributes: closeAttrs)
            closeString.draw(at: NSPoint(x: layout.closeRect.midX - closeSize.width / 2,
                                         y: layout.closeRect.midY - closeSize.height / 2),
                             withAttributes: closeAttrs)
        }

        // New tab "+" button
        if hoverNewTab {
            Theme.tabHover.setFill()
            NSBezierPath(roundedRect: newRect, xRadius: 5, yRadius: 5).fill()
        }
        let plus = "+" as NSString
        let plusAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 17, weight: .regular),
            .foregroundColor: Theme.tabText
        ]
        let plusSize = plus.size(withAttributes: plusAttrs)
        plus.draw(at: NSPoint(x: newRect.midX - plusSize.width / 2, y: newRect.midY - plusSize.height / 2),
                  withAttributes: plusAttrs)
    }

    // MARK: - Mouse

    private func index(at point: NSPoint) -> Int? {
        let (layouts, _) = computeLayout()
        for layout in layouts where layout.frame.contains(point) {
            return layout.index
        }
        return nil
    }

    override func mouseMoved(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        let (layouts, newRect) = computeLayout()
        var newHover: Int?
        var newClose = false
        for layout in layouts where layout.frame.contains(point) {
            newHover = layout.index
            newClose = layout.closeRect.contains(point)
            break
        }
        let newHoverNew = newRect.contains(point)
        if newHover != hoverIndex || newClose != hoverClose || newHoverNew != hoverNewTab {
            hoverIndex = newHover
            hoverClose = newClose
            hoverNewTab = newHoverNew
            needsDisplay = true
        }
    }

    override func mouseExited(with event: NSEvent) {
        if hoverIndex != nil || hoverClose || hoverNewTab {
            hoverIndex = nil
            hoverClose = false
            hoverNewTab = false
            needsDisplay = true
        }
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        let (layouts, newRect) = computeLayout()
        if newRect.contains(point) {
            delegate?.tabBarDidRequestNewTab(self)
            return
        }
        for layout in layouts where layout.frame.contains(point) {
            if layout.closeRect.contains(point) {
                delegate?.tabBar(self, didClose: layout.index)
            } else {
                delegate?.tabBar(self, didSelect: layout.index)
            }
            return
        }
        if event.clickCount == 2 {
            delegate?.tabBarDidRequestNewTab(self)
        }
    }

    override func rightMouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        guard let tabIndex = index(at: point) else { return }
        let menu = NSMenu()
        let closeItem = NSMenuItem(title: "Close Tab", action: #selector(contextClose(_:)), keyEquivalent: "")
        closeItem.target = self
        closeItem.representedObject = tabIndex
        menu.addItem(closeItem)
        let closeOthers = NSMenuItem(title: "Close Other Tabs", action: #selector(contextCloseOthers(_:)), keyEquivalent: "")
        closeOthers.target = self
        closeOthers.representedObject = tabIndex
        menu.addItem(closeOthers)
        NSMenu.popUpContextMenu(menu, with: event, for: self)
    }

    @objc private func contextClose(_ sender: NSMenuItem) {
        guard let index = sender.representedObject as? Int else { return }
        delegate?.tabBar(self, didClose: index)
    }

    @objc private func contextCloseOthers(_ sender: NSMenuItem) {
        guard let index = sender.representedObject as? Int else { return }
        delegate?.tabBar(self, didSelect: index)
        for i in stride(from: tabs.count - 1, through: 0, by: -1) where i != index {
            delegate?.tabBar(self, didClose: i)
        }
    }

    // MARK: - Dragging files

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        let options: [NSPasteboard.ReadingOptionKey: Any] = [.urlReadingFileURLsOnly: true]
        let urls = sender.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: options) as? [URL] ?? []
        return urls.isEmpty ? [] : .copy
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let options: [NSPasteboard.ReadingOptionKey: Any] = [.urlReadingFileURLsOnly: true]
        let urls = sender.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: options) as? [URL] ?? []
        guard !urls.isEmpty else { return false }
        delegate?.tabBar(self, didDropFiles: urls)
        return true
    }
}
