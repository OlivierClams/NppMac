import AppKit

protocol HexEditorDelegate: AnyObject {
    func hexEditorDidChangeData(_ editor: HexEditorView)
    func hexEditorSelectionDidChange(_ editor: HexEditorView)
    func hexEditorLayoutDidChange(_ editor: HexEditorView)
}

/// Native hex editor: displays raw bytes as offset | hex bytes (8, 16 or 32 per row,
/// separated into groups of 8) | ASCII. Supports overwrite editing (nibble by nibble),
/// selection, insert/delete, copy/paste of hex, undo/redo and searching.
final class HexEditorView: NSView {

    weak var delegate: HexEditorDelegate?
    var documentUndoManager: UndoManager?
    var baselineData: Data?

    private(set) var data = Data()
    var caret = 0
    var nibble = 0
    private var anchor: Int?

    /// Number of bytes shown per row: 8, 16 or 32. Changing it preserves the caret
    /// and selection, recalculates layout and scrolls the caret back into view.
    var bytesPerRow: Int {
        didSet {
            let normalized = HexLayout.normalizedBytesPerRow(bytesPerRow)
            if bytesPerRow != normalized {
                bytesPerRow = normalized
                return
            }
            guard bytesPerRow != oldValue else { return }
            nibble = 0
            invalidateMetrics()
            needsDisplay = true
            delegate?.hexEditorLayoutDidChange(self)
            if window != nil { scrollToCaret() }
        }
    }
    private let hexFont: NSFont
    private var charWidth: CGFloat = 7.2
    private var rowHeight: CGFloat = 18
    private let textInsetX: CGFloat = 10
    private let headerHeight: CGFloat = 26
    private var offsetDigits = 8

    init() {
        let size = max(11, Prefs.fontSize - 1)
        hexFont = NSFont(name: "Menlo", size: size) ?? NSFont.monospacedSystemFont(ofSize: size, weight: .regular)
        bytesPerRow = HexLayout.normalizedBytesPerRow(Prefs.hexBytesPerRow)
        super.init(frame: NSRect(x: 0, y: 0, width: 800, height: 400))
        recalculateMetrics()
        registerForDraggedTypes([])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override var undoManager: UndoManager? { documentUndoManager }

    // MARK: - Data

    func setData(_ newData: Data) {
        data = newData
        caret = clamp(caret, 0, data.count)
        anchor = nil
        nibble = 0
        invalidateMetrics()
        delegate?.hexEditorSelectionDidChange(self)
    }

    var selectionRange: Range<Int> {
        if let anchor, anchor != caret {
            return min(anchor, caret)..<max(anchor, caret)
        }
        return caret..<caret
    }

    var rowCount: Int { max(1, (data.count + bytesPerRow - 1) / bytesPerRow) }

    // MARK: - Metrics

    private func recalculateMetrics() {
        let sample = "0" as NSString
        charWidth = sample.size(withAttributes: [.font: hexFont]).width
        rowHeight = ceil(hexFont.ascender - hexFont.descender + hexFont.leading) + 5
    }

    private func invalidateMetrics() {
        let digits = String(max(1, data.count), radix: 16).count
        offsetDigits = max(8, digits + 1)
        setNeedsDisplay(bounds)
        fitInScrollView()
    }

    private var offsetX: CGFloat { textInsetX }
    private var hexX: CGFloat { offsetX + CGFloat(offsetDigits) * charWidth + charWidth * 2 }
    private var byteStride: CGFloat { charWidth * 3 }
    private var groupGap: CGFloat { charWidth * 2 }

    /// X position of the first hex digit of a column. An extra gap precedes each
    /// group of 8 bytes after the first, so the separation is visible on every row.
    func hexColumnX(_ column: Int) -> CGFloat {
        hexX + CGFloat(column) * byteStride + CGFloat(column / HexLayout.groupSize) * groupGap
    }

    /// X position of the ASCII cell matching `column`, with the same 8-byte group gap.
    func asciiColumnX(_ column: Int) -> CGFloat {
        asciiX + CGFloat(column) * charWidth + CGFloat(column / HexLayout.groupSize) * groupGap
    }

    private var asciiX: CGFloat {
        // Three character cells between the last hex digit and the ASCII column.
        hexColumnX(bytesPerRow - 1) + charWidth * 2 + charWidth * 3
    }

    var requiredWidth: CGFloat { asciiColumnX(bytesPerRow - 1) + charWidth + textInsetX }
    private var requiredHeight: CGFloat { headerHeight + CGFloat(rowCount) * rowHeight + 10 }

    func fitInScrollView() {
        guard let scrollView = enclosingScrollView else { return }
        let visible = scrollView.contentSize
        let size = NSSize(width: max(requiredWidth, visible.width), height: max(requiredHeight, visible.height))
        if abs(frame.width - size.width) > 0.5 || abs(frame.height - size.height) > 0.5 {
            setFrameSize(size)
        }
    }

    private func rowY(_ row: Int) -> CGFloat { headerHeight + CGFloat(row) * rowHeight }

    private func textAttributes(_ color: NSColor) -> [NSAttributedString.Key: Any] {
        [.font: hexFont, .foregroundColor: color]
    }

    // MARK: - Drawing

    override func draw(_ dirtyRect: NSRect) {
        Theme.background.setFill()
        dirtyRect.fill()
        let selected = selectionRange

        if dirtyRect.minY < headerHeight {
            drawHeader()
        }

        let firstRow = max(0, Int(floor((dirtyRect.minY - headerHeight) / rowHeight)))
        let lastRow = min(rowCount - 1, Int(ceil((dirtyRect.maxY - headerHeight) / rowHeight)))
        guard firstRow <= lastRow else { return }
        for row in firstRow...lastRow {
            drawRow(row, selected: selected)
        }
    }

    private func drawHeader() {
        let rect = NSRect(x: 0, y: 0, width: bounds.width, height: headerHeight)
        Theme.hexHeader.setFill()
        rect.fill()
        Theme.hexSeparator.setFill()
        NSRect(x: 0, y: headerHeight - 1, width: bounds.width, height: 1).fill()

        let attrs = textAttributes(Theme.hexOffset)
        let y = (headerHeight - rowHeight) / 2 + 1
        (L10n.t("Offset(h)") as NSString).draw(at: NSPoint(x: offsetX, y: y), withAttributes: attrs)
        for col in 0..<bytesPerRow {
            let label = String(format: "%02X", col) as NSString
            label.draw(at: NSPoint(x: hexColumnX(col), y: y), withAttributes: attrs)
        }
        ("ASCII" as NSString).draw(at: NSPoint(x: asciiX, y: y), withAttributes: attrs)
    }

    private func drawRow(_ row: Int, selected: Range<Int>) {
        let y = rowY(row)
        let textY = y + (rowHeight - (hexFont.ascender - hexFont.descender + hexFont.leading)) / 2 - hexFont.descender * 0.0
        let baseIndex = row * bytesPerRow
        let baseline = baselineData

        // Offset column
        let offsetLabel = String(format: "%0\(offsetDigits)llX", UInt64(baseIndex)) as NSString
        offsetLabel.draw(at: NSPoint(x: offsetX, y: textY), withAttributes: textAttributes(Theme.hexOffset))

        // Vertical separators
        Theme.hexSeparator.setFill()
        NSRect(x: hexX - charWidth, y: y + 2, width: 1, height: rowHeight - 4).fill()
        NSRect(x: asciiX - charWidth, y: y + 2, width: 1, height: rowHeight - 4).fill()

        for col in 0..<bytesPerRow {
            let index = baseIndex + col
            if index >= data.count { break }
            let byte = data[index]
            let hexXPos = hexColumnX(col)
            let asciiXPos = asciiColumnX(col)

            // Selection background
            if selected.contains(index) {
                Theme.hexSelection.setFill()
                NSRect(x: hexXPos - charWidth * 0.2, y: y + 1.5, width: byteStride - charWidth * 0.3, height: rowHeight - 3).fill()
                NSRect(x: asciiXPos, y: y + 1.5, width: charWidth, height: rowHeight - 3).fill()
            }

            // Caret nibble highlight
            if selected.isEmpty && index == caret {
                let caretX = hexXPos + (nibble == 1 ? charWidth : 0)
                Theme.accent.withAlphaComponent(0.35).setFill()
                NSRect(x: caretX, y: y + 1.5, width: charWidth, height: rowHeight - 3).fill()
                Theme.accent.setFill()
                NSRect(x: caretX, y: y + rowHeight - 3.5, width: charWidth, height: 2).fill()
                Theme.hexSelection.setFill()
                NSRect(x: asciiXPos, y: y + 1.5, width: charWidth, height: rowHeight - 3).fill()
            }

            var hexColor: NSColor = byte == 0 ? Theme.hexZero : Theme.text
            if let baseline, index >= baseline.count || baseline[index] != byte {
                hexColor = Theme.hexEdited
            }
            let hexLabel = String(format: "%02X", byte) as NSString
            hexLabel.draw(at: NSPoint(x: hexXPos, y: textY), withAttributes: textAttributes(hexColor))

            let printable = byte >= 32 && byte <= 126
            let asciiLabel = (printable ? String(UnicodeScalar(byte)) : ".") as NSString
            let asciiColor = printable ? Theme.hexPrintable : Theme.hexNonPrintable
            asciiLabel.draw(at: NSPoint(x: asciiXPos, y: textY), withAttributes: textAttributes(asciiColor))
        }

        // Caret at end of data (empty selection, after the last byte)
        if selected.isEmpty && caret == data.count && baseIndex <= data.count && data.count < baseIndex + bytesPerRow {
            let col = data.count - baseIndex
            let caretX = hexColumnX(col)
            Theme.accent.setFill()
            NSRect(x: caretX, y: y + 1.5, width: 2, height: rowHeight - 3).fill()
        }
    }

    // MARK: - Geometry helpers

    func byteIndex(at point: NSPoint) -> Int {
        let row = clamp(Int(floor((point.y - headerHeight) / rowHeight)), 0, rowCount - 1)
        var col = 0
        if point.x >= asciiX - charWidth * 0.5 {
            col = nearestColumn(to: point.x) { asciiColumnX($0) + charWidth / 2 }
        } else if point.x >= hexX - charWidth * 0.8 {
            col = nearestColumn(to: point.x) { hexColumnX($0) + charWidth }
        }
        col = clamp(col, 0, bytesPerRow - 1)
        return clamp(row * bytesPerRow + col, 0, data.count)
    }

    /// Nearest column to `x` using per-column centers, so the wider gap between
    /// 8-byte groups is accounted for when clicking.
    private func nearestColumn(to x: CGFloat, center: (Int) -> CGFloat) -> Int {
        var best = 0
        var bestDistance = CGFloat.greatestFiniteMagnitude
        for column in 0..<bytesPerRow {
            let distance = abs(x - center(column))
            if distance < bestDistance {
                bestDistance = distance
                best = column
            }
        }
        return best
    }

    private func scrollToCaret() {
        let row = min(caret / bytesPerRow, rowCount - 1)
        let rect = NSRect(x: 0, y: rowY(row), width: bounds.width, height: rowHeight)
        scrollToVisible(rect)
    }

    private func notifySelection() {
        delegate?.hexEditorSelectionDidChange(self)
    }

    // MARK: - Mouse

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        let point = convert(event.locationInWindow, from: nil)
        let index = byteIndex(at: point)
        if event.modifierFlags.contains(.shift), anchor != nil {
            caret = index
        } else {
            anchor = index
            caret = index
        }
        nibble = 0
        needsDisplay = true
        notifySelection()
    }

    override func mouseDragged(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        let index = byteIndex(at: point)
        if index != caret {
            caret = index
            nibble = 0
            needsDisplay = true
            notifySelection()
            scrollToCaret()
        }
    }

    // MARK: - Undo-aware mutation

    private func replaceBytes(in rawRange: Range<Int>, with bytes: [UInt8], actionName: String) {
        let lower = clamp(rawRange.lowerBound, 0, data.count)
        let upper = clamp(rawRange.upperBound, lower, data.count)
        let oldData = data
        let oldCaret = caret
        let oldAnchor = anchor
        let oldNibble = nibble
        data.replaceSubrange(lower..<upper, with: bytes)
        undoManager?.registerUndo(withTarget: self) { target in
            target.restore(oldData, caret: oldCaret, anchor: oldAnchor, nibble: oldNibble)
        }
        undoManager?.setActionName(actionName)
        dataDidMutate()
    }

    private func restore(_ newData: Data, caret newCaret: Int, anchor newAnchor: Int?, nibble newNibble: Int) {
        let prevData = data
        let prevCaret = caret
        let prevAnchor = anchor
        let prevNibble = nibble
        data = newData
        caret = clamp(newCaret, 0, data.count)
        anchor = newAnchor.map { clamp($0, 0, data.count) }
        nibble = newNibble
        undoManager?.registerUndo(withTarget: self) { target in
            target.restore(prevData, caret: prevCaret, anchor: prevAnchor, nibble: prevNibble)
        }
        dataDidMutate()
    }

    private func dataDidMutate() {
        invalidateMetrics()
        delegate?.hexEditorDidChangeData(self)
        notifySelection()
        needsDisplay = true
    }

    // MARK: - Selection helpers

    func selectAllBytes() {
        anchor = 0
        caret = data.count
        nibble = 0
        needsDisplay = true
        notifySelection()
    }

    func goToOffset(_ offset: Int) {
        caret = clamp(offset, 0, data.count)
        anchor = nil
        nibble = 0
        needsDisplay = true
        notifySelection()
        scrollToCaret()
    }

    // MARK: - Keyboard

    override func keyDown(with event: NSEvent) {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if flags.contains(.command) || flags.contains(.control) || flags.contains(.option) {
            super.keyDown(with: event)
            return
        }
        let extend = flags.contains(.shift)
        switch event.keyCode {
        case 123: moveCaret(caret - 1, extend: extend); return   // left
        case 124: moveCaret(caret + 1, extend: extend); return   // right
        case 125: moveCaret(caret + bytesPerRow, extend: extend); return // down
        case 126: moveCaret(caret - bytesPerRow, extend: extend); return // up
        case 115: moveCaret(0, extend: extend); return            // home
        case 119: moveCaret(data.count, extend: extend); return   // end
        case 116: moveCaret(caret - bytesPerRow * 16, extend: extend); return // page up
        case 121: moveCaret(caret + bytesPerRow * 16, extend: extend); return // page down
        case 51: deleteBackward(); return
        case 117: deleteForward(); return
        default: break
        }
        if let chars = event.charactersIgnoringModifiers,
           let first = chars.first,
           let value = first.hexDigitValue,
           first.isHexDigit {
            typeHex(UInt8(value))
            return
        }
        super.keyDown(with: event)
    }

    private func moveCaret(_ newIndex: Int, extend: Bool) {
        let target = clamp(newIndex, 0, data.count)
        if extend {
            if anchor == nil { anchor = caret }
        } else {
            anchor = nil
        }
        caret = target
        nibble = 0
        needsDisplay = true
        notifySelection()
        scrollToCaret()
    }

    private func typeHex(_ value: UInt8) {
        let selected = selectionRange
        if !selected.isEmpty {
            replaceBytes(in: selected, with: [value << 4], actionName: L10n.t("Edit Bytes"))
            anchor = nil
            caret = selected.lowerBound
            nibble = 1
            needsDisplay = true
            notifySelection()
            return
        }
        if caret >= data.count {
            let wasEmpty = data.isEmpty
            let position = data.count
            replaceBytes(in: position..<position, with: [value << 4], actionName: L10n.t("Insert Byte"))
            caret = position
            nibble = 1
            _ = wasEmpty
            needsDisplay = true
            notifySelection()
            scrollToCaret()
            return
        }
        var byte = data[caret]
        if nibble == 0 {
            byte = (byte & 0x0F) | (value << 4)
            replaceBytes(in: caret..<(caret + 1), with: [byte], actionName: L10n.t("Edit Byte"))
            nibble = 1
        } else {
            byte = (byte & 0xF0) | value
            replaceBytes(in: caret..<(caret + 1), with: [byte], actionName: L10n.t("Edit Byte"))
            nibble = 0
            caret = min(caret + 1, data.count)
            anchor = nil
        }
        needsDisplay = true
        notifySelection()
        scrollToCaret()
    }

    private func deleteForward() {
        let selected = selectionRange
        if !selected.isEmpty {
            replaceBytes(in: selected, with: [], actionName: L10n.t("Delete Bytes"))
            caret = selected.lowerBound
        } else if caret < data.count {
            replaceBytes(in: caret..<(caret + 1), with: [], actionName: L10n.t("Delete Byte"))
        } else {
            return
        }
        anchor = nil
        nibble = 0
        needsDisplay = true
        notifySelection()
        scrollToCaret()
    }

    private func deleteBackward() {
        let selected = selectionRange
        if !selected.isEmpty {
            replaceBytes(in: selected, with: [], actionName: L10n.t("Delete Bytes"))
            caret = selected.lowerBound
        } else if caret > 0 {
            replaceBytes(in: (caret - 1)..<caret, with: [], actionName: L10n.t("Delete Byte"))
            caret -= 1
        } else {
            return
        }
        anchor = nil
        nibble = 0
        needsDisplay = true
        notifySelection()
        scrollToCaret()
    }

    // MARK: - Standard actions

    @objc func copy(_ sender: Any?) {
        let selected = selectionRange
        guard !selected.isEmpty else { return }
        let bytes = data.subdata(in: selected)
        let hex = bytes.map { String(format: "%02X", $0) }.joined()
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(hex, forType: .string)
    }

    @objc func cut(_ sender: Any?) {
        let selected = selectionRange
        guard !selected.isEmpty else { return }
        copy(sender)
        replaceBytes(in: selected, with: [], actionName: L10n.t("Cut Bytes"))
        caret = selected.lowerBound
        anchor = nil
        nibble = 0
        needsDisplay = true
        notifySelection()
    }

    @objc func paste(_ sender: Any?) {
        guard let string = NSPasteboard.general.string(forType: .string), !string.isEmpty else { return }
        var bytes = HexEditorView.parseHex(string)
        if bytes.isEmpty {
            bytes = Array(string.utf8)
        }
        guard !bytes.isEmpty else { return }
        let selected = selectionRange
        let start: Int
        let range: Range<Int>
        if !selected.isEmpty {
            start = selected.lowerBound
            range = selected
        } else {
            start = caret
            range = caret..<min(caret + bytes.count, data.count)
        }
        replaceBytes(in: range, with: bytes, actionName: L10n.t("Paste Bytes"))
        anchor = nil
        caret = min(start + bytes.count, data.count)
        nibble = 0
        needsDisplay = true
        notifySelection()
        scrollToCaret()
    }

    @objc override func selectAll(_ sender: Any?) {
        selectAllBytes()
    }

    @objc func undo(_ sender: Any?) {
        undoManager?.undo()
    }

    @objc func redo(_ sender: Any?) {
        undoManager?.redo()
    }

    override func becomeFirstResponder() -> Bool {
        needsDisplay = true
        notifySelection()
        return super.becomeFirstResponder()
    }

    override func resignFirstResponder() -> Bool {
        needsDisplay = true
        return super.resignFirstResponder()
    }

    // MARK: - Search

    func find(_ query: String, asHex: Bool, forward: Bool) -> Bool {
        let pattern: [UInt8]
        if asHex {
            pattern = HexEditorView.parseHex(query)
        } else {
            pattern = Array(query.utf8)
        }
        guard !pattern.isEmpty, data.count >= pattern.count else { return false }
        let needle = Data(pattern)
        let nsData = data as NSData
        let full = NSRange(location: 0, length: data.count)

        if forward {
            let start = selectionRange.isEmpty ? caret : selectionRange.upperBound
            if start + pattern.count <= data.count {
                let range = nsData.range(of: needle, options: [], in: NSRange(location: start, length: data.count - start))
                if range.location != NSNotFound {
                    selectFound(range)
                    return true
                }
            }
            let wrapped = nsData.range(of: needle, options: [], in: full)
            if wrapped.location != NSNotFound {
                selectFound(wrapped)
                return true
            }
        } else {
            let start = selectionRange.isEmpty ? caret : selectionRange.lowerBound
            if start > 0 {
                let range = nsData.range(of: needle, options: .backwards, in: NSRange(location: 0, length: start))
                if range.location != NSNotFound {
                    selectFound(range)
                    return true
                }
            }
            let wrapped = nsData.range(of: needle, options: .backwards, in: full)
            if wrapped.location != NSNotFound {
                selectFound(wrapped)
                return true
            }
        }
        return false
    }

    private func selectFound(_ range: NSRange) {
        anchor = range.location
        caret = range.location + range.length
        nibble = 0
        needsDisplay = true
        notifySelection()
        scrollToCaret()
    }

    static func parseHex(_ input: String) -> [UInt8] {
        var hex = ""
        for rawToken in input.split(whereSeparator: { $0.isWhitespace || $0 == "," || $0 == ";" }) {
            var token = rawToken
            if token.hasPrefix("0x") || token.hasPrefix("0X") {
                token = token.dropFirst(2)
            }
            hex.append(contentsOf: token)
        }
        hex = hex.filter { $0.isHexDigit }
        if hex.count % 2 == 1 { hex.append("0") }
        var bytes: [UInt8] = []
        var index = hex.startIndex
        while index < hex.endIndex, let next = hex.index(index, offsetBy: 2, limitedBy: hex.endIndex) {
            if let byte = UInt8(hex[index..<next], radix: 16) {
                bytes.append(byte)
            }
            index = next
        }
        return bytes
    }
}

// MARK: - Hex toolbar

protocol HexToolbarDelegate: AnyObject {
    func hexToolbarGoToOffset(_ text: String)
    func hexToolbarFind(_ query: String, asHex: Bool, forward: Bool)
    func hexToolbarDidSelectBytesPerRow(_ bytesPerRow: Int)
    func hexToolbarCloseHexMode()
}

final class HexToolbarView: NSView, NSSearchFieldDelegate {

    weak var delegate: HexToolbarDelegate?
    let offsetField = NSTextField()
    let findField = NSSearchField()
    let modeControl = NSSegmentedControl(labels: [L10n.t("Hex"), L10n.t("Text")], trackingMode: .selectOne, target: nil, action: nil)
    let bytesPerRowControl = NSSegmentedControl(labels: HexLayout.bytesPerRowOptions.map { String($0) },
                                                trackingMode: .selectOne, target: nil, action: nil)
    private let localization = LocalizationBag()

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        translatesAutoresizingMaskIntoConstraints = false

        let offsetLabel = NSTextField(labelWithString: L10n.t("Offset (hex):"))
        offsetLabel.font = .systemFont(ofSize: 11)
        offsetLabel.textColor = .secondaryLabelColor
        localization.add { [weak offsetLabel] in offsetLabel?.stringValue = L10n.t("Offset (hex):") }

        offsetField.placeholderString = "0"
        offsetField.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        offsetField.controlSize = .small
        offsetField.target = self
        offsetField.action = #selector(goAction)
        offsetField.widthAnchor.constraint(equalToConstant: 76).isActive = true

        let goButton = NSButton(title: L10n.t("Go"), target: self, action: #selector(goAction))
        goButton.controlSize = .small
        goButton.bezelStyle = .rounded
        localization.add { [weak goButton] in goButton?.title = L10n.t("Go") }

        findField.placeholderString = L10n.t("Find bytes or text…")
        findField.controlSize = .small
        findField.font = .systemFont(ofSize: 11)
        findField.delegate = self
        findField.target = self
        findField.action = #selector(findNextAction)
        findField.widthAnchor.constraint(greaterThanOrEqualToConstant: 120).isActive = true
        localization.add { [weak findField] in findField?.placeholderString = L10n.t("Find bytes or text…") }

        modeControl.selectedSegment = 0
        modeControl.controlSize = .small
        modeControl.segmentStyle = .rounded
        localization.add { [weak modeControl] in
            modeControl?.setLabel(L10n.t("Hex"), forSegment: 0)
            modeControl?.setLabel(L10n.t("Text"), forSegment: 1)
        }

        let prevButton = NSButton(title: L10n.t("Previous"), target: self, action: #selector(findPrevAction))
        prevButton.controlSize = .small
        prevButton.bezelStyle = .rounded
        localization.add { [weak prevButton] in prevButton?.title = L10n.t("Previous") }
        let nextButton = NSButton(title: L10n.t("Next"), target: self, action: #selector(findNextAction))
        nextButton.controlSize = .small
        nextButton.bezelStyle = .rounded
        localization.add { [weak nextButton] in nextButton?.title = L10n.t("Next") }

        let bytesLabel = NSTextField(labelWithString: L10n.t("Bytes/row:"))
        bytesLabel.font = .systemFont(ofSize: 11)
        bytesLabel.textColor = .secondaryLabelColor
        localization.add { [weak bytesLabel] in bytesLabel?.stringValue = L10n.t("Bytes/row:") }

        bytesPerRowControl.selectedSegment = HexLayout.bytesPerRowOptions.firstIndex(of: Prefs.hexBytesPerRow) ?? 1
        bytesPerRowControl.controlSize = .small
        bytesPerRowControl.segmentStyle = .rounded
        bytesPerRowControl.target = self
        bytesPerRowControl.action = #selector(bytesPerRowChanged(_:))
        bytesPerRowControl.toolTip = L10n.t("Bytes per row: groups of 8 bytes are separated")
        bytesPerRowControl.setAccessibilityLabel(L10n.t("Bytes per row"))
        localization.add { [weak bytesPerRowControl] in
            bytesPerRowControl?.toolTip = L10n.t("Bytes per row: groups of 8 bytes are separated")
            bytesPerRowControl?.setAccessibilityLabel(L10n.t("Bytes per row"))
        }

        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let closeButton = NSButton(title: L10n.t("Exit Hex View"), target: self, action: #selector(closeAction))
        closeButton.controlSize = .small
        closeButton.bezelStyle = .rounded
        localization.add { [weak closeButton] in closeButton?.title = L10n.t("Exit Hex View") }

        let stack = NSStackView(views: [offsetLabel, offsetField, goButton, findField, modeControl,
                                        prevButton, nextButton, bytesLabel, bytesPerRowControl, spacer, closeButton])
        stack.orientation = .horizontal
        stack.alignment = .centerY
        stack.spacing = 6
        stack.edgeInsets = NSEdgeInsets(top: 4, left: 10, bottom: 4, right: 10)
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
            heightAnchor.constraint(equalToConstant: 34)
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// Re-applies localized labels after the interface language changed.
    func applyLocalization() {
        localization.refresh()
    }

    var searchAsHex: Bool { modeControl.selectedSegment == 0 }

    var selectedBytesPerRow: Int {
        let options = HexLayout.bytesPerRowOptions
        let index = bytesPerRowControl.selectedSegment
        return options.indices.contains(index) ? options[index] : HexLayout.defaultBytesPerRow
    }

    func setBytesPerRow(_ value: Int) {
        let normalized = HexLayout.normalizedBytesPerRow(value)
        guard let index = HexLayout.bytesPerRowOptions.firstIndex(of: normalized) else { return }
        if bytesPerRowControl.selectedSegment != index {
            bytesPerRowControl.selectedSegment = index
        }
    }

    @objc func bytesPerRowChanged(_ sender: NSSegmentedControl) {
        let index = sender.selectedSegment
        let options = HexLayout.bytesPerRowOptions
        guard options.indices.contains(index) else { return }
        delegate?.hexToolbarDidSelectBytesPerRow(options[index])
    }

    func focusFindField() {
        window?.makeFirstResponder(findField)
        findField.selectText(nil)
    }

    func focusOffsetField() {
        window?.makeFirstResponder(offsetField)
        offsetField.selectText(nil)
    }

    @objc private func goAction() {
        delegate?.hexToolbarGoToOffset(offsetField.stringValue)
    }

    @objc private func findNextAction() {
        delegate?.hexToolbarFind(findField.stringValue, asHex: searchAsHex, forward: true)
    }

    @objc private func findPrevAction() {
        delegate?.hexToolbarFind(findField.stringValue, asHex: searchAsHex, forward: false)
    }

    @objc private func closeAction() {
        delegate?.hexToolbarCloseHexMode()
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        if commandSelector == #selector(NSResponder.cancelOperation(_:)) {
            window?.makeFirstResponder(enclosingScrollView?.documentView)
            return true
        }
        return false
    }
}
