import AppKit

extension EditorViewController {

    // MARK: - Basic replacement helpers

    /// Applies replacements in reverse order so earlier ranges stay valid.
    func replaceRanges(_ edits: [(NSRange, String)]) {
        guard !edits.isEmpty, !document.isHexMode else { return }
        let sorted = edits.sorted { $0.0.location > $1.0.location }
        let tm = document.undoManager
        tm.beginUndoGrouping()
        for (range, string) in sorted {
            let clamped = range.clamped(to: textView.textLength)
            if textView.shouldChangeText(in: clamped, replacementString: string) {
                textView.textStorage?.replaceCharacters(in: clamped, with: string)
                textView.didChangeText()
            }
        }
        tm.endUndoGrouping()
    }

    func replaceSelection(with string: String) {
        guard !document.isHexMode else { return }
        let range = textView.selectedRange()
        if textView.shouldChangeText(in: range, replacementString: string) {
            textView.textStorage?.replaceCharacters(in: range, with: string)
            textView.didChangeText()
        }
    }

    // MARK: - Line helpers

    /// Line ranges (including the trailing newline) touched by the selection.
    func selectedLineRanges() -> [NSRange] {
        let ns = textView.string as NSString
        let selection = textView.selectedRange()
        let start = min(selection.location, ns.length)
        var end = selection.length > 0 ? min(selection.upperBound, ns.length) : start
        if selection.length > 0, end > start, ns.character(at: end - 1) == 10 {
            end -= 1
        }
        let first = ns.lineRange(for: NSRange(location: start, length: 0))
        let last = ns.lineRange(for: NSRange(location: min(end, ns.length), length: 0))
        var result: [NSRange] = []
        var location = first.location
        let limit = last.upperBound
        while location <= limit, location <= ns.length {
            let lineRange = ns.lineRange(for: NSRange(location: location, length: 0))
            result.append(lineRange)
            if lineRange.upperBound <= location { break }
            location = lineRange.upperBound
            if location >= limit { break }
        }
        return result
    }

    var selectedFirstLineNumber: Int {
        guard let first = selectedLineRanges().first else { return 1 }
        return lineNumber(for: first.location, lineStarts: lineStarts)
    }

    var selectedLastLineNumber: Int {
        guard let last = selectedLineRanges().last else { return 1 }
        return lineNumber(for: last.location, lineStarts: lineStarts)
    }

    func selectLines(firstLine: Int, lastLine: Int) {
        let ns = textView.string as NSString
        let first = clamp(firstLine, 1, lineStarts.count)
        let last = clamp(lastLine, first, lineStarts.count)
        let start = lineStarts[first - 1]
        var end: Int
        if last < lineStarts.count {
            end = lineStarts[last]
        } else {
            end = ns.length
        }
        let length = max(0, min(end, ns.length) - start)
        textView.setSelectedRange(NSRange(location: start, length: length))
        textView.scrollRangeToVisible(NSRange(location: start, length: min(length, 1)))
    }

    // MARK: - Indentation

    func shiftIndent(outdent: Bool) {
        guard !document.isHexMode else { return }
        let ns = textView.string as NSString
        let lines = selectedLineRanges()
        guard !lines.isEmpty else { return }
        let firstLine = selectedFirstLineNumber
        let lastLine = selectedLastLineNumber
        let unit = Prefs.useSpaces ? String(repeating: " ", count: max(1, Prefs.tabWidth)) : "\t"
        let tabWidth = max(1, Prefs.tabWidth)
        var edits: [(NSRange, String)] = []
        for line in lines {
            let length = min(line.length, ns.length - line.location)
            if !outdent {
                if length == 0 && line.location >= ns.length { continue }
                edits.append((NSRange(location: line.location, length: 0), unit))
            } else {
                if length > 0, ns.character(at: line.location) == 9 {
                    edits.append((NSRange(location: line.location, length: 1), ""))
                } else {
                    var count = 0
                    while count < tabWidth, count < length, ns.character(at: line.location + count) == 32 {
                        count += 1
                    }
                    if count > 0 {
                        edits.append((NSRange(location: line.location, length: count), ""))
                    }
                }
            }
        }
        guard !edits.isEmpty else { return }
        replaceRanges(edits)
        selectLines(firstLine: firstLine, lastLine: lastLine)
    }

    // MARK: - Source formatting

    /// Formats the selected lines (or the whole document) like Code::Blocks'
    /// Source Code Formatter plugin. Uses the current indentation preference.
    func formatSourceCode() {
        guard !document.isHexMode, SourceFormatter.isSupported(document.language) else { return }
        let ns = textView.string as NSString
        guard ns.length > 0 else { return }
        let selection = textView.selectedRange()
        let hasSelection = selection.length > 0
        let blockStart: Int
        let blockEnd: Int
        if hasSelection {
            let start = min(selection.location, ns.length)
            let end = min(selection.upperBound, ns.length)
            blockStart = ns.lineRange(for: NSRange(location: start, length: 0)).location
            let last = max(blockStart, min(max(end - 1, start), ns.length - 1))
            blockEnd = ns.lineRange(for: NSRange(location: last, length: 0)).upperBound
        } else {
            blockStart = 0
            blockEnd = ns.length
        }
        guard blockEnd > blockStart else { return }
        let range = NSRange(location: blockStart, length: blockEnd - blockStart)
        let original = ns.substring(with: range)
        let indentUnit = Prefs.useSpaces
            ? String(repeating: " ", count: max(1, Prefs.tabWidth))
            : "\t"
        let context = SourceFormatter.contextBefore(ns.substring(to: blockStart), language: document.language)
        let formatted = SourceFormatter.format(original, language: document.language,
                                               indentUnit: indentUnit, initialContext: context)
        guard formatted != original else { return }
        replaceRanges([(range, formatted)])
        if hasSelection {
            let length = (formatted as NSString).length
            let selected = NSRange(location: blockStart, length: length)
            textView.setSelectedRange(selected)
            textView.scrollRangeToVisible(NSRange(location: blockStart, length: min(1, length)))
        } else {
            let caret = min(selection.location, textView.textLength)
            textView.setSelectedRange(NSRange(location: caret, length: 0))
        }
        textView.needsDisplay = true
    }

    // MARK: - Line operations

    func duplicateLine() {
        guard !document.isHexMode else { return }
        let ns = textView.string as NSString
        let lines = selectedLineRanges()
        var edits: [(NSRange, String)] = []
        for line in lines {
            let length = min(line.length, ns.length - line.location)
            let text = ns.substring(with: NSRange(location: line.location, length: length))
            let insertion = text.hasSuffix("\n") ? text : "\n" + text
            edits.append((NSRange(location: line.upperBound, length: 0), insertion))
        }
        replaceRanges(edits)
    }

    func deleteLine() {
        guard !document.isHexMode else { return }
        let ns = textView.string as NSString
        let lines = selectedLineRanges()
        guard let first = lines.first, let last = lines.last else { return }
        var start = first.location
        let end = min(last.upperBound, ns.length)
        if end == ns.length, end > start, ns.character(at: end - 1) != 10, start > 0 {
            start -= 1
        }
        replaceRanges([(NSRange(location: start, length: end - start), "")])
    }

    func moveLine(up: Bool) {
        guard !document.isHexMode else { return }
        let ns = textView.string as NSString
        let lines = selectedLineRanges()
        guard let first = lines.first, let last = lines.last else { return }
        let firstLine = lineNumber(for: first.location, lineStarts: lineStarts)
        let lastLine = lineNumber(for: last.location, lineStarts: lineStarts)

        if up {
            guard firstLine > 1 else { return }
            let prevStart = lineStarts[firstLine - 2]
            let blockStart = lineStarts[firstLine - 1]
            let blockEnd = min(last.upperBound, ns.length)
            let prevText = ns.substring(with: NSRange(location: prevStart, length: blockStart - prevStart))
            let blockText = ns.substring(with: NSRange(location: blockStart, length: blockEnd - blockStart))
            let combined: String
            if blockText.hasSuffix("\n") {
                combined = blockText + prevText
            } else {
                combined = blockText + "\n" + String(prevText.dropLast())
            }
            replaceRanges([(NSRange(location: prevStart, length: blockEnd - prevStart), combined)])
            selectLines(firstLine: firstLine - 1, lastLine: lastLine - 1)
        } else {
            guard lastLine < lineStarts.count else { return }
            let blockStart = lineStarts[firstLine - 1]
            let nextStart = min(last.upperBound, ns.length)
            let blockText = ns.substring(with: NSRange(location: blockStart, length: nextStart - blockStart))
            guard blockText.hasSuffix("\n") else { return }
            let nextRange = ns.lineRange(for: NSRange(location: nextStart, length: 0))
            let nextText = ns.substring(with: nextRange)
            let combined: String
            if nextText.hasSuffix("\n") {
                combined = nextText + blockText
            } else {
                combined = nextText + "\n" + String(blockText.dropLast())
            }
            replaceRanges([(NSRange(location: blockStart, length: nextRange.upperBound - blockStart), combined)])
            selectLines(firstLine: firstLine + 1, lastLine: lastLine + 1)
        }
    }

    func toggleComment() {
        guard !document.isHexMode else { return }
        let token = document.language.lineCommentToken ?? "#"
        let tokenNS = token as NSString
        let ns = textView.string as NSString
        let lines = selectedLineRanges()
        guard !lines.isEmpty else { return }
        let firstLine = selectedFirstLineNumber
        let lastLine = selectedLastLineNumber

        func indentationEnd(in text: NSString) -> Int {
            var idx = 0
            while idx < text.length, text.character(at: idx) == 32 || text.character(at: idx) == 9 { idx += 1 }
            return idx
        }
        func hasToken(_ text: NSString, at index: Int) -> Bool {
            guard index + tokenNS.length <= text.length else { return false }
            return text.substring(with: NSRange(location: index, length: tokenNS.length)) == token
        }

        var allCommented = true
        var anyContent = false
        for line in lines {
            let text = ns.substring(with: line) as NSString
            if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { continue }
            anyContent = true
            if !hasToken(text, at: indentationEnd(in: text)) {
                allCommented = false
                break
            }
        }
        guard anyContent else { return }

        var edits: [(NSRange, String)] = []
        for line in lines {
            let length = min(line.length, ns.length - line.location)
            let text = ns.substring(with: NSRange(location: line.location, length: length)) as NSString
            if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { continue }
            let indent = indentationEnd(in: text)
            if allCommented {
                var removeLength = tokenNS.length
                if indent + removeLength < text.length, text.character(at: indent + removeLength) == 32 {
                    removeLength += 1
                }
                edits.append((NSRange(location: line.location + indent, length: removeLength), ""))
            } else {
                edits.append((NSRange(location: line.location + indent, length: 0), token + " "))
            }
        }
        replaceRanges(edits)
        selectLines(firstLine: firstLine, lastLine: lastLine)
    }

    // MARK: - Case / whitespace / sorting

    func transformCase(_ transform: (String) -> String) {
        guard !document.isHexMode else { return }
        let ns = textView.string as NSString
        let selection = textView.selectedRange()
        if selection.length > 0 {
            let original = ns.substring(with: selection)
            let changed = transform(original)
            if changed != original {
                replaceRanges([(selection, changed)])
                textView.setSelectedRange(NSRange(location: selection.location, length: (changed as NSString).length))
            }
        } else if ns.length > 0 && ns.length < 1_500_000 {
            let original = ns as String
            let changed = transform(original)
            if changed != original {
                replaceRanges([(NSRange(location: 0, length: ns.length), changed)])
                textView.setSelectedRange(NSRange(location: 0, length: 0))
            }
        }
    }

    func trimTrailingWhitespace() {
        guard !document.isHexMode else { return }
        let ns = textView.string as NSString
        let selection = textView.selectedRange()
        let blockStart = selection.length > 0 ? ns.lineRange(for: NSRange(location: min(selection.location, ns.length), length: 0)).location : 0
        let blockEnd = selection.length > 0
            ? ns.lineRange(for: NSRange(location: max(0, min(selection.upperBound, ns.length) - 1), length: 0)).upperBound
            : ns.length
        guard blockEnd > blockStart else { return }
        let block = ns.substring(with: NSRange(location: blockStart, length: blockEnd - blockStart)) as NSString
        guard let regex = try? NSRegularExpression(pattern: "[ \\t]+(?=\\n|$)", options: []) else { return }
        var edits: [(NSRange, String)] = []
        for match in regex.matches(in: block as String, options: [], range: NSRange(location: 0, length: block.length)) {
            edits.append((NSRange(location: blockStart + match.range.location, length: match.range.length), ""))
        }
        replaceRanges(edits)
    }

    func sortLines(ascending: Bool) {
        guard !document.isHexMode else { return }
        let ns = textView.string as NSString
        let lines = selectedLineRanges()
        guard let first = lines.first, let last = lines.last else { return }
        let firstLine = selectedFirstLineNumber
        let lastLine = selectedLastLineNumber
        let blockRange = NSRange(location: first.location, length: min(last.upperBound, ns.length) - first.location)
        let block = ns.substring(with: blockRange)
        guard !block.isEmpty else { return }
        let endsWithNewline = block.hasSuffix("\n")
        var parts = block.components(separatedBy: "\n")
        if endsWithNewline { parts.removeLast() }
        let sorted = parts.sorted { a, b in
            let result = a.localizedCaseInsensitiveCompare(b)
            if result == .orderedSame { return ascending ? a < b : a > b }
            return ascending ? result == .orderedAscending : result == .orderedDescending
        }
        var replacement = sorted.joined(separator: "\n")
        if endsWithNewline { replacement += "\n" }
        guard replacement != block else { return }
        replaceRanges([(blockRange, replacement)])
        selectLines(firstLine: firstLine, lastLine: lastLine)
    }

    func joinLines() {
        guard !document.isHexMode else { return }
        let ns = textView.string as NSString
        let lines = selectedLineRanges()
        guard lines.count > 1, let first = lines.first, let last = lines.last else { return }
        let firstLine = selectedFirstLineNumber
        let blockRange = NSRange(location: first.location, length: min(last.upperBound, ns.length) - first.location)
        let block = ns.substring(with: blockRange)
        let endsWithNewline = block.hasSuffix("\n")
        var parts = block.components(separatedBy: "\n")
        if endsWithNewline { parts.removeLast() }
        let joined = parts.enumerated().map { index, part -> String in
            if index == 0 { return part }
            return " " + part.drop(while: { $0 == " " || $0 == "\t" })
        }.joined()
        let replacement = endsWithNewline ? joined + "\n" : joined
        replaceRanges([(blockRange, replacement)])
        selectLines(firstLine: firstLine, lastLine: firstLine)
    }

    // MARK: - Navigation

    func goToLine(_ line: Int) {
        guard !document.isHexMode, !lineStarts.isEmpty else { return }
        let target = clamp(line, 1, lineStarts.count)
        let location = lineStarts[target - 1]
        let range = NSRange(location: location, length: 0)
        textView.setSelectedRange(range)
        textView.scrollRangeToVisible(range)
        centerLineIfNeeded(target)
        view.window?.makeFirstResponder(textView)
    }

    private func centerLineIfNeeded(_ line: Int) {
        guard let layoutManager = textView.layoutManager, let container = textView.textContainer else { return }
        let location = lineStarts[clamp(line - 1, 0, lineStarts.count - 1)]
        guard location < textView.textLength else { return }
        let glyph = layoutManager.glyphIndexForCharacter(at: location)
        let rect = layoutManager.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
        let visibleHeight = scrollView.contentView.bounds.height
        let targetY = max(0, rect.midY - visibleHeight / 2 + textView.textContainerInset.height)
        scrollView.contentView.scroll(to: NSPoint(x: 0, y: targetY))
        scrollView.reflectScrolledClipView(scrollView.contentView)
        _ = container
    }

    func goToMatchingBrace() {
        guard !document.isHexMode else { return }
        let ns = textView.string as NSString
        let length = ns.length
        guard length > 0 else { return }
        let selection = textView.selectedRange()
        let pairs: [unichar: unichar] = [40: 41, 91: 93, 123: 125] // ( [ {
        let reverse: [unichar: unichar] = [41: 40, 93: 91, 125: 123]
        var index = min(selection.location, length - 1)
        var ch = ns.character(at: index)
        if pairs[ch] == nil && reverse[ch] == nil {
            if index > 0 {
                index -= 1
                ch = ns.character(at: index)
            }
        }
        if let open = pairs[ch] {
            var depth = 0
            var i = index
            while i < length {
                let c = ns.character(at: i)
                if c == ch { depth += 1 }
                else if c == open {
                    depth -= 1
                    if depth == 0 {
                        let range = NSRange(location: i, length: 1)
                        textView.setSelectedRange(range)
                        textView.scrollRangeToVisible(range)
                        view.window?.makeFirstResponder(textView)
                        return
                    }
                }
                i += 1
            }
        } else if let open = reverse[ch] {
            var depth = 0
            var i = index
            while i >= 0 {
                let c = ns.character(at: i)
                if c == ch { depth += 1 }
                else if c == open {
                    depth -= 1
                    if depth == 0 {
                        let range = NSRange(location: i, length: 1)
                        textView.setSelectedRange(range)
                        textView.scrollRangeToVisible(range)
                        view.window?.makeFirstResponder(textView)
                        return
                    }
                }
                i -= 1
            }
        }
        NSSound.beep()
    }

    // MARK: - Find highlighting

    func clearFindHighlights() {
        guard isViewLoaded, let layoutManager = textView.layoutManager else { return }
        layoutManager.removeTemporaryAttribute(.backgroundColor, forCharacterRange: textView.allTextRange)
    }

    func applyFindHighlights(ranges: [NSRange], current: NSRange?) {
        guard isViewLoaded, let layoutManager = textView.layoutManager else { return }
        clearFindHighlights()
        let full = textView.allTextRange
        for range in ranges {
            let clamped = range.clamped(to: full.length)
            guard clamped.length > 0 else { continue }
            layoutManager.addTemporaryAttribute(.backgroundColor, value: Theme.findMatch, forCharacterRange: clamped)
        }
        if let current {
            let clamped = current.clamped(to: full.length)
            if clamped.length > 0 {
                layoutManager.addTemporaryAttribute(.backgroundColor, value: Theme.findCurrent, forCharacterRange: clamped)
            }
        }
    }
}
