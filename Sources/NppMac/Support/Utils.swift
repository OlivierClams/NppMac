import AppKit

func clamp<T: Comparable>(_ value: T, _ lower: T, _ upper: T) -> T {
    min(max(value, lower), upper)
}

extension String {
    var ns: NSString { self as NSString }
}

extension NSRange {
    var upperBound: Int { location + length }
    func clamped(to maxLength: Int) -> NSRange {
        let loc = clamp(location, 0, maxLength)
        let len = clamp(length, 0, maxLength - loc)
        return NSRange(location: loc, length: len)
    }
    var isEmpty: Bool { length == 0 }
}

extension NSColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        let r = CGFloat((hex >> 16) & 0xFF) / 255.0
        let g = CGFloat((hex >> 8) & 0xFF) / 255.0
        let b = CGFloat(hex & 0xFF) / 255.0
        self.init(srgbRed: r, green: g, blue: b, alpha: alpha)
    }
}

/// Offsets (UTF-16) of the first character of every line.
func computeLineStarts(_ text: NSString) -> [Int] {
    var starts: [Int] = [0]
    let length = text.length
    var index = 0
    while index < length {
        let range = text.rangeOfCharacter(from: .newlines,
                                          options: [],
                                          range: NSRange(location: index, length: length - index))
        if range.location == NSNotFound { break }
        starts.append(range.location + 1)
        index = range.location + 1
    }
    return starts
}

func lineNumber(for location: Int, lineStarts: [Int]) -> Int {
    guard !lineStarts.isEmpty else { return 1 }
    var low = 0
    var high = lineStarts.count - 1
    while low < high {
        let mid = (low + high + 1) / 2
        if lineStarts[mid] <= location {
            low = mid
        } else {
            high = mid - 1
        }
    }
    return low + 1
}

extension String {
    func replacingLineEndings(with ending: LineEnding) -> String {
        replacingOccurrences(of: "\n", with: ending.sequence)
    }

    /// Normalises CRLF / CR to LF.
    func normalizingLineEndings() -> String {
        replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
    }

    var isSingleLine: Bool {
        !contains("\n") && !contains("\r")
    }
}

extension NSTextView {
    var textLength: Int { (string as NSString).length }
    var allTextRange: NSRange { NSRange(location: 0, length: textLength) }

    func characterIndexForPoint(_ point: NSPoint) -> Int {
        guard let layoutManager, let textContainer else { return 0 }
        let containerPoint = NSPoint(x: point.x - textContainerOrigin.x,
                                     y: point.y - textContainerOrigin.y)
        let glyphIndex = layoutManager.glyphIndex(for: containerPoint, in: textContainer)
        return layoutManager.characterIndexForGlyph(at: glyphIndex)
    }
}

func showError(_ message: String, informative: String = "") {
    let alert = NSAlert()
    alert.alertStyle = .warning
    alert.messageText = message
    alert.informativeText = informative
    alert.addButton(withTitle: L10n.t("OK"))
    alert.runModal()
}

func askSaveChanges(name: String) -> NSApplication.ModalResponse {
    let alert = NSAlert()
    alert.alertStyle = .warning
    alert.messageText = L10n.f("Do you want to save the changes made to “%@”?", name)
    alert.informativeText = L10n.t("Your changes will be lost if you don’t save them.")
    alert.addButton(withTitle: L10n.t("Save"))
    alert.addButton(withTitle: L10n.t("Don’t Save"))
    alert.addButton(withTitle: L10n.t("Cancel"))
    return alert.runModal()
}
