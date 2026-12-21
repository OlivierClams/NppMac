import AppKit

final class LineNumberRulerView: NSRulerView {

    weak var editor: EditorViewController?
    private var dragAnchorLine: Int?

    init(scrollView: NSScrollView, editor: EditorViewController) {
        self.editor = editor
        super.init(scrollView: scrollView, orientation: .verticalRuler)
        self.clientView = editor.textView
        ruleThickness = 48
    }

    required init(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Drawing

    override func drawHashMarksAndLabels(in rect: NSRect) {
        guard let editor, let textView = editor.textView,
              let layoutManager = textView.layoutManager,
              let textContainer = textView.textContainer,
              let scrollView = scrollView else { return }

        Theme.gutterBackground.setFill()
        bounds.fill()

        // Separator on the right edge.
        Theme.gutterSeparator.setFill()
        NSRect(x: bounds.width - 1, y: 0, width: 1, height: bounds.height).fill()

        let visibleRect = scrollView.contentView.bounds
        let inset = textView.textContainerInset
        let ns = textView.string as NSString
        let lineStarts = editor.lineStarts
        guard !lineStarts.isEmpty else { return }

        let glyphRange = layoutManager.glyphRange(forBoundingRect: visibleRect, in: textContainer)
        let charRange = layoutManager.characterRange(forGlyphRange: glyphRange, actualGlyphRange: nil)
        let firstLine = max(0, lineNumber(for: charRange.location, lineStarts: lineStarts) - 1)
        let lastLine = min(lineStarts.count - 1, lineNumber(for: min(charRange.upperBound, ns.length), lineStarts: lineStarts) - 1)

        let fontSize = max(9, (textView.font?.pointSize ?? 13) - 2)
        let normalFont = NSFont.monospacedDigitSystemFont(ofSize: fontSize, weight: .regular)
        let boldFont = NSFont.monospacedDigitSystemFont(ofSize: fontSize, weight: .bold)
        let caretLine = editor.currentLineIndex
        let bookmarks = editor.document.bookmarks
        let rightEdge = bounds.width - 9

        if firstLine <= lastLine {
            for lineIndex in firstLine...lastLine {
                let number = lineIndex + 1
                let start = lineStarts[lineIndex]
                var fragmentY: CGFloat
                var fragmentHeight: CGFloat
                if start < ns.length {
                    let glyphIndex = layoutManager.glyphIndexForCharacter(at: start)
                    let fragment = layoutManager.lineFragmentRect(forGlyphAt: glyphIndex, effectiveRange: nil)
                    fragmentY = fragment.minY
                    fragmentHeight = fragment.height
                } else {
                    let extra = layoutManager.extraLineFragmentRect
                    if extra.height > 0 {
                        fragmentY = extra.minY
                        fragmentHeight = extra.height
                    } else {
                        fragmentY = layoutManager.usedRect(for: textContainer).maxY
                        fragmentHeight = textView.font?.pointSize ?? 16
                    }
                }
                let y = fragmentY + inset.height - visibleRect.minY
                let drawRect = NSRect(x: 0, y: y, width: bounds.width, height: fragmentHeight)
                if !drawRect.intersects(rect) { continue }

                let isCurrent = (lineIndex == caretLine)
                if isCurrent {
                    Theme.gutterCurrentText.withAlphaComponent(0.08).setFill()
                    drawRect.fill()
                }

                // Bookmark marker
                if bookmarks.contains(number) {
                    let dotSize: CGFloat = 6
                    let dotRect = NSRect(x: 7, y: drawRect.midY - dotSize / 2 + 1, width: dotSize, height: dotSize)
                    Theme.bookmark.setFill()
                    NSBezierPath(ovalIn: dotRect).fill()
                }

                let attrs: [NSAttributedString.Key: Any] = [
                    .font: isCurrent ? boldFont : normalFont,
                    .foregroundColor: isCurrent ? Theme.gutterCurrentText : Theme.gutterText
                ]
                let label = "\(number)" as NSString
                let size = label.size(withAttributes: attrs)
                label.draw(at: NSPoint(x: rightEdge - size.width, y: drawRect.midY - size.height / 2 + 1),
                           withAttributes: attrs)
            }
        }
    }

    // MARK: - Click & drag to select lines

    private func lineIndex(at event: NSEvent) -> Int {
        guard let editor, let textView = editor.textView,
              let layoutManager = textView.layoutManager,
              let textContainer = textView.textContainer,
              let scrollView = scrollView else { return 0 }
        let local = convert(event.locationInWindow, from: nil)
        let visibleRect = scrollView.contentView.bounds
        let ns = textView.string as NSString
        let containerPoint = NSPoint(x: 0, y: local.y + visibleRect.minY - textView.textContainerInset.height)
        var fraction: CGFloat = 0
        let charIndex = layoutManager.characterIndex(for: containerPoint, in: textContainer,
                                                     fractionOfDistanceBetweenInsertionPoints: &fraction)
        let idx = min(max(0, charIndex), ns.length)
        return max(0, lineNumber(for: idx, lineStarts: editor.lineStarts) - 1)
    }

    private func selectLines(from first: Int, to second: Int, in textView: NSTextView) {
        let ns = textView.string as NSString
        let lineStarts = editor?.lineStarts ?? [0]
        let low = max(0, min(first, second))
        let high = min(lineStarts.count - 1, max(first, second))
        guard low <= high, low < lineStarts.count else { return }
        let start = lineStarts[low]
        let lineRange = ns.lineRange(for: NSRange(location: min(start, ns.length), length: 0))
        let end = high + 1 < lineStarts.count ? lineStarts[high + 1] : lineRange.upperBound
        let length = max(0, min(end, ns.length) - start)
        textView.setSelectedRange(NSRange(location: start, length: length))
    }

    override func mouseDown(with event: NSEvent) {
        guard let editor, let textView = editor.textView else { return }
        window?.makeFirstResponder(textView)
        let line = lineIndex(at: event)
        dragAnchorLine = line
        selectLines(from: line, to: line, in: textView)
    }

    override func mouseDragged(with event: NSEvent) {
        guard let editor, let textView = editor.textView, let anchor = dragAnchorLine else { return }
        let line = lineIndex(at: event)
        selectLines(from: anchor, to: line, in: textView)
    }

    override func mouseUp(with event: NSEvent) {
        dragAnchorLine = nil
    }
}
