import AppKit

final class CodeTextView: NSTextView {

    weak var editor: EditorViewController?

    // MARK: - Background (current line highlight)

    override func drawBackground(in rect: NSRect) {
        super.drawBackground(in: rect)
        guard Prefs.highlightCurrentLine,
              selectedRanges.count <= 1,
              let layoutManager else { return }
        let ns = string as NSString
        let location = min(selectedRange().location, ns.length)
        let lineRange = ns.lineRange(for: NSRange(location: location, length: 0))
        let glyphRange = layoutManager.glyphRange(forCharacterRange: lineRange, actualCharacterRange: nil)
        let origin = textContainerOrigin
        layoutManager.enumerateLineFragments(forGlyphRange: glyphRange) { fragmentRect, _, _, _, _ in
            var r = fragmentRect
            r.origin.x = 0
            r.origin.y += origin.y
            r.size.width = self.bounds.width
            let clipped = r.intersection(rect)
            if !clipped.isEmpty {
                Theme.currentLine.setFill()
                clipped.fill()
            }
        }
    }

    // MARK: - Indentation

    override func insertNewline(_ sender: Any?) {
        guard Prefs.autoIndent else {
            super.insertNewline(sender)
            return
        }
        let ns = string as NSString
        let selection = selectedRange()
        let lineRange = ns.lineRange(for: NSRange(location: min(selection.location, ns.length), length: 0))
        let prefixLength = max(0, min(selection.location, ns.length) - lineRange.location)
        let prefix = ns.substring(with: NSRange(location: lineRange.location, length: prefixLength))
        var indent = ""
        for ch in prefix {
            if ch == " " || ch == "\t" { indent.append(ch) } else { break }
        }
        super.insertNewline(sender)
        if !indent.isEmpty {
            insertText(indent, replacementRange: selectedRange())
        }
    }

    override func insertTab(_ sender: Any?) {
        let selection = selectedRange()
        let ns = string as NSString
        if selection.length > 0, ns.substring(with: selection).contains("\n") {
            editor?.shiftIndent(outdent: false)
            return
        }
        if Prefs.useSpaces {
            let width = max(1, Prefs.tabWidth)
            let lineRange = ns.lineRange(for: NSRange(location: min(selection.location, ns.length), length: 0))
            let column = selection.location - lineRange.location
            let spaces = width - (column % width)
            insertText(String(repeating: " ", count: spaces), replacementRange: selection)
        } else {
            insertText("\t", replacementRange: selection)
        }
    }

    override func insertBacktab(_ sender: Any?) {
        editor?.shiftIndent(outdent: true)
    }

    // MARK: - Paste normalisation

    override func paste(_ sender: Any?) {
        guard let raw = NSPasteboard.general.string(forType: .string) else {
            super.paste(sender)
            return
        }
        let normalized = raw.normalizingLineEndings()
        insertText(normalized, replacementRange: selectedRange())
    }

    // MARK: - Invisibles (spaces, tabs, EOL)

    /// Called by `CodeLayoutManager` right after the glyphs have been drawn.
    func drawInvisibles(forGlyphRange glyphsToShow: NSRange, at origin: NSPoint, layoutManager: NSLayoutManager) {
        let showSpaces = Prefs.showInvisibles
        let showEOL = Prefs.showEOL
        guard (showSpaces || showEOL), let textContainer, let font = self.font else { return }
        let ns = string as NSString
        let charRange = layoutManager.characterRange(forGlyphRange: glyphsToShow, actualGlyphRange: nil)
        guard charRange.length > 0, charRange.length < 20000 else { return }
        let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: Theme.invisible]
        let spaceString = "·" as NSString
        let tabString = "→" as NSString
        let eolString = "¶" as NSString
        let spaceSize = spaceString.size(withAttributes: attrs)
        var i = charRange.location
        while i < charRange.upperBound {
            let c = ns.character(at: i)
            if showSpaces && (c == 32 || c == 9) {
                let glyphIndex = layoutManager.glyphIndexForCharacter(at: i)
                let rect = layoutManager.boundingRect(forGlyphRange: NSRange(location: glyphIndex, length: 1), in: textContainer)
                if c == 32 {
                    spaceString.draw(at: NSPoint(x: origin.x + rect.midX - spaceSize.width / 2,
                                                 y: origin.y + rect.minY),
                                     withAttributes: attrs)
                } else {
                    tabString.draw(at: NSPoint(x: origin.x + rect.minX + 1, y: origin.y + rect.minY),
                                   withAttributes: attrs)
                }
            } else if showEOL && c == 10 {
                let glyphIndex = layoutManager.glyphIndexForCharacter(at: i)
                let used = layoutManager.lineFragmentUsedRect(forGlyphAt: glyphIndex, effectiveRange: nil)
                eolString.draw(at: NSPoint(x: origin.x + used.maxX + 1, y: origin.y + used.minY),
                               withAttributes: attrs)
            }
            i += 1
        }
    }

    // MARK: - Drag & drop of files

    private func draggedFileURLs(_ info: NSDraggingInfo) -> [URL] {
        let options: [NSPasteboard.ReadingOptionKey: Any] = [.urlReadingFileURLsOnly: true]
        let urls = info.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: options) as? [URL] ?? []
        return urls
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        if !draggedFileURLs(sender).isEmpty { return .copy }
        return super.draggingEntered(sender)
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        if !draggedFileURLs(sender).isEmpty { return .copy }
        return super.draggingUpdated(sender)
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let urls = draggedFileURLs(sender)
        if !urls.isEmpty {
            editor?.openFiles(urls)
            return true
        }
        return super.performDragOperation(sender)
    }

    // MARK: - Word completion

    override func completions(forPartialWordRange charRange: NSRange, indexOfSelectedItem index: UnsafeMutablePointer<Int>) -> [String] {
        guard let editor else { return super.completions(forPartialWordRange: charRange, indexOfSelectedItem: index) ?? [] }
        let words = editor.completions(forPartialWordRange: charRange)
        if words.isEmpty {
            return super.completions(forPartialWordRange: charRange, indexOfSelectedItem: index) ?? []
        }
        index.pointee = 0
        return words
    }
}

// MARK: - Layout manager

/// Draws whitespace / end-of-line markers on top of the glyphs when enabled in preferences.
final class CodeLayoutManager: NSLayoutManager {
    override func drawGlyphs(forGlyphRange glyphsToShow: NSRange, at origin: NSPoint) {
        super.drawGlyphs(forGlyphRange: glyphsToShow, at: origin)
        guard glyphsToShow.length > 0,
              let container = textContainer(forGlyphAt: glyphsToShow.location, effectiveRange: nil),
              let textView = container.textView as? CodeTextView else { return }
        textView.drawInvisibles(forGlyphRange: glyphsToShow, at: origin, layoutManager: self)
    }
}
