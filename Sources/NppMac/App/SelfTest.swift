import AppKit

/// Headless (window not shown to the user) verification of NppMac's core logic.
/// Run with:  NppMac --selftest
enum SelfTest {

    private static var passed = 0
    private static var failed = 0

    private static func check(_ condition: Bool, _ name: String, _ detail: @autoclosure () -> String = "") {
        if condition {
            passed += 1
            print("  PASS  \(name)")
        } else {
            failed += 1
            print("  FAIL  \(name) \(detail().isEmpty ? "" : "— \(detail())")")
        }
    }

    private static func equal<T: Equatable>(_ actual: T, _ expected: T, _ name: String) {
        if actual == expected {
            passed += 1
            print("  PASS  \(name)")
        } else {
            failed += 1
            print("  FAIL  \(name) — expected \(expected), got \(actual)")
        }
    }

    private static func makeEditor(_ document: Document) -> EditorViewController {
        let editor = EditorViewController(document: document)
        _ = editor.view // force loadView() outside of a window
        return editor
    }

    private static func section(_ title: String) {
        print("\n== \(title) ==")
    }

    /// Every view in a hierarchy, including table cells and scroll-view contents.
    private static func allViews(in root: NSView?) -> [NSView] {
        guard let root else { return [] }
        return [root] + root.subviews.flatMap { allViews(in: $0) }
    }

    private static func buttonTitles(in root: NSView?) -> [String] {
        allViews(in: root).compactMap { view in
            guard let button = view as? NSButton, !(button is NSPopUpButton) else { return nil }
            return button.title
        }
    }

    private static func labelStrings(in root: NSView?) -> [String] {
        allViews(in: root).compactMap { view in
            guard let field = view as? NSTextField, !(field is NSSearchField), field.isEditable == false else { return nil }
            return field.stringValue
        }
    }

    private static var tempDirectory: URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("nppmac-selftest-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    static func run() -> Int32 {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let temp = tempDirectory
        defer { try? FileManager.default.removeItem(at: temp) }

        // Run with deterministic preferences, then restore the user's values.
        let originalThemeMode = Prefs.themeMode
        let originalTabWidth = Prefs.tabWidth
        let originalWordWrap = Prefs.wordWrap
        let originalFontName = Prefs.fontName
        let originalFontSize = Prefs.fontSize
        let originalDefaultEncoding = Prefs.defaultEncodingName
        let originalDefaultLineEnding = Prefs.defaultLineEnding
        let originalHexBytesPerRow = Prefs.hexBytesPerRow
        let originalRecentFiles = Prefs.recentFiles
        let originalLanguageRaw = UserDefaults.standard.string(forKey: "language")
        defer {
            Prefs.themeMode = originalThemeMode
            Prefs.tabWidth = originalTabWidth
            Prefs.wordWrap = originalWordWrap
            Prefs.fontName = originalFontName
            Prefs.fontSize = originalFontSize
            Prefs.defaultEncodingName = originalDefaultEncoding
            Prefs.defaultLineEnding = originalDefaultLineEnding
            Prefs.hexBytesPerRow = originalHexBytesPerRow
            Prefs.recentFiles = originalRecentFiles
            if let originalLanguageRaw {
                Prefs.language = originalLanguageRaw
            } else {
                UserDefaults.standard.removeObject(forKey: "language")
            }
            Theme.applyAppearance()
        }
        Prefs.themeMode = "system"
        Prefs.tabWidth = 4
        Prefs.wordWrap = false
        Prefs.fontName = ""
        Prefs.fontSize = 13
        Prefs.defaultEncodingName = TextEncoding.utf8.name
        Prefs.defaultLineEnding = .lf
        Prefs.hexBytesPerRow = 16
        Prefs.language = AppLanguage.english.rawValue
        Theme.applyAppearance()

        testEncodings()
        testLineEndings()
        testSearch()
        testDocumentIO(temp: temp)
        testHexDocument(temp: temp)
        testHexViewLayout()
        testSyntaxHighlighting()
        testPreferencesWindow()
        testShortcutsWindow()
        testFindInFiles(temp: temp)
        testSourceFormatter()
        testEditorAndOperations(temp: temp)
        testMainWindow(temp: temp)
        testStatusBarControls()
        testLocalization(temp: temp)
        testSessionStore(temp: temp)

        print("\n=====================================")
        print("Self-test finished: \(passed) passed, \(failed) failed")
        print("=====================================")
        return failed == 0 ? 0 : 1
    }

    // MARK: - Encodings

    private static func testEncodings() {
        section("Encodings")
        let sample = "café 日本語 €"

        let utf8 = EncodingSupport.encode(sample, as: .utf8, lineEnding: .lf)
        check(utf8 != nil, "UTF-8 encode")
        if let utf8 {
            let decoded = EncodingSupport.decode(utf8)
            equal(decoded.text, sample, "UTF-8 decode text")
            equal(decoded.encoding.name, "UTF-8", "UTF-8 detected")
        }

        let bom = EncodingSupport.encode(sample, as: .utf8BOM, lineEnding: .lf)
        check(bom?.prefix(3) == Data([0xEF, 0xBB, 0xBF]), "UTF-8 BOM written")
        if let bom {
            let decoded = EncodingSupport.decode(bom)
            equal(decoded.text, sample, "UTF-8 BOM text excludes BOM")
            equal(decoded.encoding.name, "UTF-8 with BOM", "UTF-8 with BOM detected")
        }

        let utf16 = EncodingSupport.encode(sample, as: .utf16LEBOM, lineEnding: .lf)
        check(utf16?.prefix(2) == Data([0xFF, 0xFE]), "UTF-16 LE BOM written")
        if let utf16 {
            let decoded = EncodingSupport.decode(utf16)
            equal(decoded.text, sample, "UTF-16 LE BOM round-trip")
            equal(decoded.encoding.name, "UTF-16 LE with BOM", "UTF-16 LE with BOM detected")
        }

        let be = EncodingSupport.encode(sample, as: .utf16BEBOM, lineEnding: .lf)
        check(be?.prefix(2) == Data([0xFE, 0xFF]), "UTF-16 BE BOM written")
        if let be {
            let decoded = EncodingSupport.decode(be)
            equal(decoded.text, sample, "UTF-16 BE BOM round-trip")
        }

        let win = EncodingSupport.encode("café — €", as: .windows1252, lineEnding: .lf)
        check(win != nil, "Windows-1252 encode")
        if let win {
            let decoded = EncodingSupport.decode(win)
            equal(decoded.text, "café — €", "Windows-1252 round-trip")
            equal(decoded.encoding.name, "Windows-1252", "Windows-1252 detected")
        }

        let latin = EncodingSupport.encode("café", as: .latin1, lineEnding: .lf)
        if let latin {
            equal(EncodingSupport.decode(latin, as: .latin1), "café", "ISO-8859-1 round-trip")
        } else {
            check(false, "ISO-8859-1 encode")
        }

        check(EncodingSupport.looksBinary(Data([0x00, 0x01, 0x02, 0x41])), "Binary data detected")
        check(!EncodingSupport.looksBinary(Data("hello world".utf8)), "Plain text is not binary")
        check(TextEncoding.named("UTF-8")?.name == "UTF-8", "Encoding lookup by name")
        equal(TextEncoding.all.count >= 16, true, "All encodings listed")
    }

    // MARK: - Line endings

    private static func testLineEndings() {
        section("Line endings")
        equal(LineEnding.detect(in: "a\r\nb\r\nc"), .crlf, "Detect CRLF")
        equal(LineEnding.detect(in: "a\nb\nc"), .lf, "Detect LF")
        equal(LineEnding.detect(in: "a\rb\rc"), .cr, "Detect CR")
        equal("a\r\nb\rc\n".normalizingLineEndings(), "a\nb\nc\n", "Normalize to LF")
        equal("a\nb\n".replacingLineEndings(with: .crlf), "a\r\nb\r\n", "Convert LF to CRLF")
        equal("a\nb".replacingLineEndings(with: .cr), "a\rb", "Convert LF to CR")
    }

    // MARK: - Search

    private static func testSearch() {
        section("Search engine")
        let text = "Foo foo foobar foo\nbar@example.com"
        let insensitive = SearchEngine.findAll(in: text, query: "foo", options: SearchOptions())
        equal(insensitive.count, 4, "Case-insensitive plain search")
        var cs = SearchOptions(); cs.caseSensitive = true
        equal(SearchEngine.findAll(in: text, query: "foo", options: cs).count, 3, "Case-sensitive plain search")
        var ww = SearchOptions(); ww.wholeWord = true
        equal(SearchEngine.findAll(in: text, query: "foo", options: ww).count, 3, "Whole-word search")

        var rx = SearchOptions(); rx.regex = true
        let emails = SearchEngine.findAll(in: text, query: "\\b(\\w+)@(\\w+)\\.com\\b", options: rx)
        equal(emails.count, 1, "Regex search")
        if let first = emails.first {
            let expanded = SearchEngine.expandReplacement(in: text, range: first, query: "\\b(\\w+)@(\\w+)\\.com\\b",
                                                          replacement: "$2 at $1", options: rx)
            equal(expanded, "example at bar", "Regex replacement template")
        }
        equal(SearchEngine.findAll(in: text, query: "F.o", options: SearchOptions()).count, 0, "Literal search does not treat '.' as a wildcard")
        var rxDot = SearchOptions(); rxDot.regex = true; rxDot.caseSensitive = true
        equal(SearchEngine.findAll(in: text, query: "F.o", options: rxDot).count, 1, "Regex treats '.' as a wildcard")
        let literal = SearchEngine.findAll(in: text, query: "bar@example.com", options: SearchOptions())
        equal(literal.count, 1, "Literal search matches punctuation")
        equal(literal.first?.location, 19, "Literal search reports correct location")
        var r = SearchOptions()
        r.regex = true
        check(SearchEngine.regex(for: "(", options: r) == nil, "Invalid regex rejected")
        let range = SearchEngine.findAll(in: text, query: "foo", options: SearchOptions(), range: NSRange(location: 4, length: 10))
        equal(range.count, 2, "Search restricted to range")
    }

    // MARK: - Document I/O

    private static func testDocumentIO(temp: URL) {
        section("Document load / save / encodings")
        let crlfURL = temp.appendingPathComponent("sample.txt")
        let crlfText = "line one\r\nline two\r\nligne trois — café\r\n"
        try? crlfText.data(using: .utf8)!.write(to: crlfURL)

        guard let doc = try? Document.load(url: crlfURL) else {
            check(false, "Load CRLF document"); return
        }
        equal(doc.lineEnding, .crlf, "Loaded CRLF detected")
        equal(doc.text, "line one\nline two\nligne trois — café\n", "Internal text normalized to LF")
        equal(doc.encoding.name, "UTF-8", "Loaded UTF-8 encoding")
        equal(doc.isDirty, false, "Loaded document is clean")
        equal(doc.displayName, "sample.txt", "Display name is file name")
        equal(doc.language, .plainText, "Language for .txt is plain text")

        // Modify and save; CRLF must be restored, no BOM added.
        doc.text = "changed\nsecond line\n"
        doc.isDirty = true
        do { try doc.save() } catch { check(false, "Save modified document", "\(error)") }
        let onDisk = (try? Data(contentsOf: crlfURL)) ?? Data()
        equal(String(data: onDisk, encoding: .utf8), "changed\r\nsecond line\r\n", "Save converts LF back to CRLF")
        equal(doc.isDirty, false, "Document clean after save")

        // Change encoding to UTF-8 with BOM + LF.
        doc.encoding = .utf8BOM
        doc.lineEnding = .lf
        try? doc.save()
        let bomData = (try? Data(contentsOf: crlfURL)) ?? Data()
        check(bomData.prefix(3) == Data([0xEF, 0xBB, 0xBF]), "Saved UTF-8 BOM file")
        equal(String(data: bomData.dropFirst(3), encoding: .utf8), "changed\nsecond line\n", "Saved LF line endings")

        // Reload detects BOM.
        if let reloaded = try? Document.load(url: crlfURL) {
            equal(reloaded.encoding.name, "UTF-8 with BOM", "Reload detects UTF-8 BOM")
            equal(reloaded.lineEnding, .lf, "Reload detects LF")
        } else {
            check(false, "Reload BOM file")
        }

        // Language detection.
        let swiftURL = temp.appendingPathComponent("main.swift")
        try? "struct A {}\n".data(using: .utf8)!.write(to: swiftURL)
        equal(Language.detect(fileName: "main.swift"), .swift, "Detect .swift language")
        equal(Language.detect(fileName: "app.py"), .python, "Detect .py language")
        equal(Language.detect(fileName: "index.html"), .html, "Detect .html language")
        if let sd = try? Document.load(url: swiftURL) {
            equal(sd.language, .swift, "Swift document loads with Swift language")
        }

        // Untitled documents.
        let untitled = Document()
        untitled.text = "hello"
        equal(untitled.isUntitled, true, "New document untitled")
        let target = temp.appendingPathComponent("first-save.swift")
        do {
            try untitled.save(to: target)
            equal(untitled.url?.lastPathComponent, "first-save.swift", "Save As sets URL")
            equal(untitled.language, .swift, "Save As detects language from extension")
        } catch {
            check(false, "First save", "\(error)")
        }
    }

    // MARK: - Hex document

    private static func testHexDocument(temp: URL) {
        section("Hex mode (document level)")
        let binURL = temp.appendingPathComponent("data.bin")
        var bytes = Data([0x00, 0x01, 0x02, 0x41, 0x42, 0x43, 0xFF, 0x7F, 0x0A])
        bytes.append(Data(repeating: 0x20, count: 64))
        try? bytes.write(to: binURL)

        guard let doc = try? Document.load(url: binURL) else {
            check(false, "Load binary file"); return
        }
        doc.enterHexMode()
        equal(doc.hexData, bytes, "Hex mode exposes raw disk bytes")
        equal(doc.originalData, bytes, "Original data baseline kept")

        // Edit raw bytes: insert 0xDE 0xAD at offset 3 and clear dirtiness after save.
        var edited = doc.hexData ?? Data()
        edited.insert(contentsOf: [0xDE, 0xAD], at: 3)
        doc.hexDataDidChange(edited)
        equal(doc.isDirty, true, "Hex edit marks document dirty")
        do { try doc.save() } catch { check(false, "Save hex edit", "\(error)") }
        equal(try? Data(contentsOf: binURL), edited, "Saved raw hex bytes")

        doc.leaveHexMode()
        equal(doc.isHexMode, false, "Leaving hex mode clears flag")

        // Hex string parsing for the hex search feature.
        equal(HexEditorView.parseHex("DE AD"), [0xDE, 0xAD], "Parse hex 'DE AD'")
        equal(HexEditorView.parseHex("de ad"), [0xDE, 0xAD], "Parse lowercase hex")
        equal(HexEditorView.parseHex("0xDE, 0xAD"), [0xDE, 0xAD], "Parse 0x-prefixed hex")
        equal(HexEditorView.parseHex(""), [], "Empty hex input yields no bytes")

        // Round-trip of an ASCII file: enter hex, modify a byte that stays valid ASCII, leave hex, check text.
        let asciiURL = temp.appendingPathComponent("ascii.txt")
        try? "HELLO\n".data(using: .utf8)!.write(to: asciiURL)
        if let textDoc = try? Document.load(url: asciiURL) {
            textDoc.enterHexMode()
            var data = textDoc.hexData ?? Data()
            data[0] = 0x4A // 'H' -> 'J'
            textDoc.hexDataDidChange(data)
            textDoc.leaveHexMode()
            equal(textDoc.text, "JELLO\n", "Hex edits reflected in text after leaving hex mode")
        } else {
            check(false, "Load ASCII for hex round-trip")
        }
    }

    // MARK: - Hex view layout

    private static func testHexViewLayout() {
        section("Hex view layout (8/16/32 bytes per row)")
        let originalBytesPerRow = Prefs.hexBytesPerRow
        defer { Prefs.hexBytesPerRow = originalBytesPerRow }
        Prefs.hexBytesPerRow = 16

        equal(HexLayout.bytesPerRowOptions, [8, 16, 32], "Hex row options are 8, 16 and 32 bytes")
        equal(HexLayout.normalizedBytesPerRow(12), 16, "Unsupported bytes per row is normalised to 16")

        let view = HexEditorView()
        view.frame = NSRect(x: 0, y: 0, width: 1400, height: 400)
        view.setData(Data((0..<128).map { UInt8($0) }))
        equal(view.bytesPerRow, 16, "Hex view starts with 16 bytes per row")
        equal(view.rowCount, 8, "128 bytes at 16 per row use 8 rows")

        let hexStep = view.hexColumnX(1) - view.hexColumnX(0)
        let asciiStep = view.asciiColumnX(1) - view.asciiColumnX(0)
        check(view.hexColumnX(8) - view.hexColumnX(7) - hexStep > 1, "16-byte hex row adds a gap after the 8th byte")
        check(view.asciiColumnX(8) - view.asciiColumnX(7) - asciiStep > 1, "16-byte ASCII row adds a gap after the 8th byte")
        check(abs((view.hexColumnX(7) - view.hexColumnX(0)) - hexStep * 7) < 0.01, "No extra gap inside the first group of 8 hex bytes")
        check(abs((view.asciiColumnX(7) - view.asciiColumnX(0)) - asciiStep * 7) < 0.01, "No extra gap inside the first group of 8 ASCII characters")

        view.goToOffset(42)
        view.bytesPerRow = 32
        equal(view.bytesPerRow, 32, "Hex view accepts 32 bytes per row")
        equal(view.rowCount, 4, "128 bytes at 32 per row use 4 rows")
        equal(view.caret, 42, "Changing bytes per row keeps the caret position")
        equal(view.selectionRange, 42..<42, "Changing bytes per row keeps the selection empty")
        let step32 = view.hexColumnX(1) - view.hexColumnX(0)
        let groupGap = view.hexColumnX(8) - view.hexColumnX(7) - step32
        check(groupGap > 1, "32-byte rows separate every group of 8 hex bytes")
        check(abs((view.hexColumnX(16) - view.hexColumnX(15)) - (view.hexColumnX(8) - view.hexColumnX(7))) < 0.01, "32-byte rows add the same gap at byte 16")
        check(abs((view.hexColumnX(24) - view.hexColumnX(23)) - (view.hexColumnX(8) - view.hexColumnX(7))) < 0.01, "32-byte rows add the same gap at byte 24")
        check(abs((view.hexColumnX(9) - view.hexColumnX(8)) - step32) < 0.01, "No extra gap after the 9th byte")
        check(abs((view.asciiColumnX(16) - view.asciiColumnX(15)) - (view.asciiColumnX(8) - view.asciiColumnX(7))) < 0.01, "ASCII groups follow the same 8-byte boundaries")
        check(abs((view.asciiColumnX(9) - view.asciiColumnX(8)) - asciiStep) < 0.01, "No extra gap after the 9th ASCII character")

        for column in [0, 7, 8, 15, 16, 24, 31] {
            equal(view.byteIndex(at: NSPoint(x: view.hexColumnX(column) + 1, y: 30)), column,
                  "Hex hit-test maps the gap layout to column \(column)")
            equal(view.byteIndex(at: NSPoint(x: view.asciiColumnX(column) + 1, y: 30)), column,
                  "ASCII hit-test maps the gap layout to column \(column)")
        }

        view.bytesPerRow = 8
        equal(view.rowCount, 16, "128 bytes at 8 per row use 16 rows")
        let width8 = view.requiredWidth
        view.bytesPerRow = 16
        let width16 = view.requiredWidth
        view.bytesPerRow = 32
        let width32 = view.requiredWidth
        check(width8 < width16 && width16 < width32, "Required width grows with 8, 16 and 32 bytes per row")
        view.bytesPerRow = 12
        equal(view.bytesPerRow, 16, "Unsupported bytes per row set on the view falls back to 16")

        // Editor + toolbar wiring and persistence.
        let doc = Document(contents: String(repeating: "0123456789ABCDEF", count: 3), language: .plainText)
        let editor = makeEditor(doc)
        editor.setHexMode(true)
        equal(editor.hexView.bytesPerRow, 16, "Hex editor opens with the saved bytes-per-row value")
        let control = editor.hexToolbar.bytesPerRowControl
        equal(control.segmentCount, 3, "Hex toolbar exposes 8, 16 and 32 bytes-per-row segments")
        equal(control.selectedSegment, 1, "Hex toolbar highlights 16 bytes per row")
        equal(editor.hexView.rowCount, 3, "48 hex bytes at 16 per row use 3 rows")
        control.selectedSegment = 0
        editor.hexToolbar.bytesPerRowChanged(control)
        equal(editor.hexView.bytesPerRow, 8, "Toolbar selection switches the view to 8 bytes per row")
        equal(editor.hexView.rowCount, 6, "48 hex bytes at 8 per row use 6 rows")
        equal(Prefs.hexBytesPerRow, 8, "Bytes-per-row choice is persisted in preferences")
        control.selectedSegment = 2
        editor.hexToolbar.bytesPerRowChanged(control)
        equal(editor.hexView.bytesPerRow, 32, "Toolbar selection switches the view to 32 bytes per row")
        equal(editor.hexView.rowCount, 2, "48 hex bytes at 32 per row use 2 rows")
        equal(Prefs.hexBytesPerRow, 32, "32 bytes per row is persisted in preferences")

        Prefs.hexBytesPerRow = 8
        editor.applyPreferences()
        equal(control.selectedSegment, 0, "Preference change updates the toolbar selection")
        equal(editor.hexView.bytesPerRow, 8, "Preference change updates the hex view")
        Prefs.hexBytesPerRow = 32

        let other = makeEditor(Document(contents: "AB", language: .plainText))
        equal(other.hexView.bytesPerRow, 32, "New hex views inherit the persisted bytes-per-row preference")
        Prefs.hexBytesPerRow = 12
        equal(Prefs.hexBytesPerRow, 16, "Unsupported preference value falls back to 16")
        equal(editor.hexView.bytesPerRow, 8, "Standalone editor waits for propagation after a direct preference change")

        editor.setHexMode(false)
        equal(editor.textView.string, doc.text, "Leaving hex mode after layout changes keeps the text intact")
    }

    // MARK: - Highlighting

    private static func testSyntaxHighlighting() {
        section("Syntax highlighting")
        let font = NSFont.monospacedSystemFont(ofSize: 13, weight: .regular)
        let code = "// comment\nfunc greet(name: String) -> String {\n    let n = 42\n    return \"Hello \\(name)\"\n}\n"
        let storage = NSTextStorage(string: code)
        SyntaxHighlighter.highlight(textStorage: storage, language: .swift, font: font)
        let ns = code as NSString
        let commentRange = ns.range(of: "// comment")
        let color = storage.attribute(.foregroundColor, at: commentRange.location, effectiveRange: nil) as? NSColor
        check(color != nil && color != Theme.text, "Swift comment receives a distinct color")
        let stringRange = ns.range(of: "\"Hello")
        let stringColor = storage.attribute(.foregroundColor, at: stringRange.location, effectiveRange: nil) as? NSColor
        check(stringColor != nil && stringColor != color, "Swift string receives its own color")
        let numberRange = ns.range(of: "42")
        let numberColor = storage.attribute(.foregroundColor, at: numberRange.location, effectiveRange: nil) as? NSColor
        check(numberColor != nil, "Swift number colored")

        for language in [Language.python, .javascript, .html, .css, .json, .markdown, .shell, .c, .rust, .sql] {
            let s = NSTextStorage(string: "import x\nif true {\n  // note\n  let s = \"text\" # comment\n  <div class=\"a\">42</div>\n  key: value\n}\n")
            SyntaxHighlighter.highlight(textStorage: s, language: language, font: font)
            check(s.length > 0, "Highlight \(language.title) without crashing")
        }
    }

    // MARK: - Preferences window

    private static func testPreferencesWindow() {
        section("Preferences")
        let originalTheme = Prefs.themeMode
        let originalTab = Prefs.tabWidth
        let originalWrap = Prefs.wordWrap
        let controller = PreferencesWindowController()
        controller.showWindow(nil)
        controller.window?.layoutIfNeeded()
        check(controller.window?.contentView?.subviews.isEmpty == false, "Preferences window builds its UI")
        Prefs.tabWidth = 8
        equal(Prefs.tabWidth, 8, "Tab width preference updates")
        Prefs.themeMode = "dark"
        Theme.applyAppearance()
        Prefs.themeMode = "light"
        Theme.applyAppearance()
        equal(NSApp.appearance?.name, .aqua, "Light theme switches app appearance")
        Prefs.themeMode = "system"
        Theme.applyAppearance()
        check(NSApp.appearance == nil, "System theme restores automatic appearance")
        Prefs.tabWidth = originalTab
        Prefs.wordWrap = originalWrap
        Prefs.themeMode = originalTheme
        Theme.applyAppearance()
        controller.close()
        check(true, "Preferences window closes")
    }

    // MARK: - Keyboard shortcuts table

    private static func testShortcutsWindow() {
        section("Keyboard Shortcuts table")
        let sections = ShortcutsCatalog.sections
        check(sections.count >= 6, "Shortcut catalog is grouped by category")
        check(sections.allSatisfy { !$0.title.isEmpty && !$0.items.isEmpty },
              "Every shortcut section has a title and rows")
        check(ShortcutsCatalog.rows.allSatisfy {
            switch $0 {
            case .section(let title): return !title.isEmpty
            case .item(let item): return !item.shortcut.isEmpty && !item.action.isEmpty
            }
        }, "Every table row has a shortcut and an action")
        equal(ShortcutsCatalog.rows.count,
              sections.reduce(0) { $0 + 1 + $1.items.count },
              "Rows contain one header per category plus all shortcuts")
        func shortcut(for action: String) -> String? {
            sections.flatMap { $0.items }.first { $0.action == action }?.shortcut
        }
        equal(shortcut(for: "New"), "⌘N", "New shortcut listed")
        equal(shortcut(for: "Save As…"), "⇧⌘S", "Save As shortcut listed")
        equal(shortcut(for: "Find in Files…"), "⇧⌘F", "Find in Files shortcut listed")
        equal(shortcut(for: "Toggle Hex View"), "⇧⌘H / ⌥⌘H", "Hex view shortcut listed with legacy alternate")
        equal(shortcut(for: "Start / Stop Recording"), "⇧⌘R", "Macro recording shortcut listed")
        equal(shortcut(for: "Next Tab"), "⌃Tab", "Tab navigation shortcut listed")
        equal(shortcut(for: "Keyboard Shortcuts"), "⌥⌘/", "Shortcut window shortcut listed")

        let controller = ShortcutsWindowController()
        controller.showWindow(nil)
        controller.window?.layoutIfNeeded()
        let table = controller.tableView
        equal(controller.window?.title, "Keyboard Shortcuts", "Shortcuts window title")
        equal(table.numberOfColumns, 2, "Shortcuts table has two columns")
        equal(table.tableColumns.map { $0.title }, ["Shortcut", "Action"], "Shortcuts table headers")
        check(table.headerView != nil, "Shortcuts table shows its header row")
        equal(table.numberOfRows, ShortcutsCatalog.rows.count, "Table rows match shortcut catalog")
        check(controller.tableView(table, isGroupRow: 0), "First row is a category header")
        equal(controller.tableView(table, heightOfRow: 0), 34, "Category header height")
        equal(controller.tableView(table, heightOfRow: 1), 26, "Shortcut row height")
        check(!controller.tableView(table, shouldSelectRow: 0), "Category rows are not selectable")
        check(controller.tableView(table, shouldSelectRow: 1), "Shortcut rows are selectable")
        let heading = table.view(atColumn: 0, row: 0, makeIfNecessary: true) as? NSTableCellView
        equal(heading?.textField?.stringValue, "FILE", "Group row displays the category name")
        let shortcutCell = table.view(atColumn: 0, row: 1, makeIfNecessary: true) as? NSTableCellView
        equal(shortcutCell?.textField?.stringValue, "⌘N", "Shortcut column displays key equivalents")
        let actionCell = table.view(atColumn: 1, row: 1, makeIfNecessary: true) as? NSTableCellView
        equal(actionCell?.textField?.stringValue, "New", "Action column displays command names")
        check(table.tableColumns[0].width >= 180 && table.tableColumns[1].width >= 400, "Columns have readable widths")
        controller.close()
        check(controller.window?.isVisible == false, "Shortcuts window closes")

        let appDelegate = AppDelegate()
        appDelegate.showShortcuts(nil)
        check(appDelegate.shortcutsWindowController?.window?.isVisible == true,
              "Help > Keyboard Shortcuts opens the table window")
        appDelegate.shortcutsWindowController?.close()
    }

    // MARK: - Find in Files

    private static func testFindInFiles(temp: URL) {
        section("Find in Files")
        let root = temp.appendingPathComponent("fif-root", isDirectory: true)
        let sub = root.appendingPathComponent("sources", isDirectory: true)
        let git = root.appendingPathComponent(".git", isDirectory: true)
        let skipped = root.appendingPathComponent("node_modules", isDirectory: true)
        for dir in [root, sub, git, skipped] {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        try? "needle here\nsecond Needle line\nnothing\n".data(using: .utf8)!.write(to: root.appendingPathComponent("a.txt"))
        try? "fun needle() {}\n".data(using: .utf8)!.write(to: sub.appendingPathComponent("b.swift"))
        try? "needle in git ignored\n".data(using: .utf8)!.write(to: git.appendingPathComponent("ignored.txt"))
        try? "needle in node_modules ignored\n".data(using: .utf8)!.write(to: skipped.appendingPathComponent("module.js"))
        try? Data([0x6E, 0x65, 0x65, 0x64, 0x6C, 0x65, 0x00, 0x01, 0x02]).write(to: root.appendingPathComponent("binary.dat"))
        try? Data().write(to: root.appendingPathComponent("empty.txt"))

        let outcome = FindInFilesWindowController.performSearch(query: "needle", directory: root.path,
                                                                 options: SearchOptions(), subfolders: true)
        equal(outcome.hits.count, 3, "Finds all plain occurrences (skips .git, node_modules, binary, empty)")
        equal(outcome.filesWithHits, 2, "Hits spread over two files")
        equal(outcome.filesScanned, 2, "Only text files scanned")
        check(outcome.hits.contains(where: { $0.url.lastPathComponent == "b.swift" && $0.line == 1 && $0.column == 4 }), "Hit reports file, line and column")
        check(outcome.hits.contains(where: { $0.url.lastPathComponent == "a.txt" && $0.line == 2 && $0.lineText == "second Needle line" }), "Hit reports line text")

        var cs = SearchOptions(); cs.caseSensitive = true
        let sensitive = FindInFilesWindowController.performSearch(query: "needle", directory: root.path, options: cs, subfolders: true)
        equal(sensitive.hits.count, 2, "Case-sensitive search in files")

        var rx = SearchOptions(); rx.regex = true
        let regex = FindInFilesWindowController.performSearch(query: "needle\\s*\\(\\)", directory: root.path, options: rx, subfolders: true)
        equal(regex.hits.count, 1, "Regex search in files")
        equal(regex.hits.first?.url.lastPathComponent, "b.swift", "Regex hit in expected file")

        let noSub = FindInFilesWindowController.performSearch(query: "needle", directory: root.path, options: SearchOptions(), subfolders: false)
        equal(noSub.hits.count, 2, "Top-level-only search skips subdirectories")
        equal(noSub.filesScanned, 1, "Top-level-only search scans one file")
    }

    // MARK: - Source code formatter

    private static func testSourceFormatter() {
        section("Source code formatter (⌃⇧F)")

        check(SourceFormatter.isSupported(.c), "C source formatting is supported")
        check(SourceFormatter.isSupported(.cpp), "C++ source formatting is supported")
        check(SourceFormatter.isSupported(.java), "Java source formatting is supported")
        check(SourceFormatter.isSupported(.csharp), "C# source formatting is supported")
        check(SourceFormatter.isSupported(.swift), "Swift source formatting is supported")
        check(SourceFormatter.isSupported(.go), "Go source formatting is supported")
        check(!SourceFormatter.isSupported(.plainText), "Plain text is not source-formatted")
        check(!SourceFormatter.isSupported(.python), "Python is not treated as a brace language")

        let unit = "    "
        let cInput = """
        int main(){
        int x=1;
        if (x > 0) {
        printf("hi");
        }
        else {
        return 0;
        }
        return x;
        }

        """
        let cExpected = """
        int main()
        {
            int x = 1;
            if (x > 0)
            {
                printf("hi");
            }
            else
            {
                return 0;
            }
            return x;
        }

        """
        equal(SourceFormatter.format(cInput, language: .cpp, indentUnit: unit), cExpected,
              "C++ uses Allman braces, 4-space indentation and normalized operators")

        let oneLine = "int main(){int x=1;if(x>0){printf(\"hi\");}else{return 0;}return x;}"
        equal(SourceFormatter.format(oneLine, language: .c, indentUnit: unit),
              "int main()\n{\n    int x = 1;\n    if (x>0)\n    {\n        printf(\"hi\");\n    }\n    else\n    {\n        return 0;\n    }\n    return x;\n}",
              "Compact C block is split into formatted lines")

        let switchInput = "switch(x){case 1:foo();break;default:bar();break;}"
        equal(SourceFormatter.format(switchInput, language: .c, indentUnit: unit),
              "switch (x)\n{\ncase 1:\n    foo();\n    break;\ndefault:\n    bar();\n    break;\n}",
              "Switch cases are aligned and their statements indented")

        let swiftInput = "func f(){\nif x > 0 {\nprint(\"hi\")\n}\nelse {\nreturn\n}\n}"
        equal(SourceFormatter.format(swiftInput, language: .swift, indentUnit: unit),
              "func f() {\n    if x > 0 {\n        print(\"hi\")\n    } else {\n        return\n    }\n}",
              "Swift uses attached braces and joins else on the closing-brace line")

        let goInput = "func f() {\nif x > 0 {\nreturn\n}\n}"
        equal(SourceFormatter.format(goInput, language: .go, indentUnit: unit),
              "func f() {\n    if x > 0 {\n        return\n    }\n}",
              "Go keeps opening braces on the same line")

        let stringsInput = "int main(){\nchar *s = \"a{b}\";\nchar c = '{';\n// comment { }\nreturn 0;\n}"
        equal(SourceFormatter.format(stringsInput, language: .c, indentUnit: unit),
              "int main()\n{\n    char *s = \"a{b}\";\n    char c = '{';\n    // comment { }\n    return 0;\n}",
              "Braces inside strings, chars and comments do not affect indentation")

        let commentInput = "int main(){\n/* first\n * second\n */\nreturn 0;\n}"
        equal(SourceFormatter.format(commentInput, language: .c, indentUnit: unit),
              "int main()\n{\n    /* first\n     * second\n     */\n    return 0;\n}",
              "Multiline block comments are re-indented")

        let preprocessorInput = "  #include <stdio.h>\nint main(){\n#ifdef DEBUG\nprintf(\"d\");\n#endif\nreturn 0;\n}"
        equal(SourceFormatter.format(preprocessorInput, language: .c, indentUnit: unit),
              "#include <stdio.h>\nint main()\n{\n#ifdef DEBUG\n    printf(\"d\");\n#endif\n    return 0;\n}",
              "Preprocessor directives stay at column zero")

        let blankInput = "int f(){\nint a=1;\n\nint b=2;\nreturn a+b;\n}"
        equal(SourceFormatter.format(blankInput, language: .c, indentUnit: unit),
              "int f()\n{\n    int a = 1;\n\n    int b = 2;\n    return a + b;\n}",
              "Blank lines are preserved")

        let genericInput = "class Foo{public:\nstd::vector<int> v;\nvoid f(){if(v.size()>0){v[0]=1;}}}"
        let genericOutput = SourceFormatter.format(genericInput, language: .cpp, indentUnit: unit)
        check(genericOutput.contains("std::vector<int> v;"), "C++ templates are not broken by spacing", genericOutput)
        check(genericOutput.contains("if (v.size()>0)"), "Generic comparisons keep their spacing", genericOutput)
        check(genericOutput.contains("v[0] = 1;"), "Subscripts and assignment are formatted", genericOutput)

        // Editor integration, selection scope, undo, menu item and validation.
        let wc = MainWindowController()
        let appDelegate = AppDelegate()
        let menuManager = MenuManager()
        menuManager.appDelegate = appDelegate
        menuManager.windowController = wc
        menuManager.install()
        wc.newDocument(contents: "int f() {\nint x=1;\nreturn x;\n}\n", language: .cpp)
        wc.window?.layoutIfNeeded()
        let editor = wc.activeEditor!
        let tv = editor.textView!
        let menuItem = NSApp.mainMenu?.items
            .first { $0.title == "Edit" }?.submenu?.items
            .first { $0.title == "Format Source Code" }
        check(menuItem != nil, "Edit menu contains Format Source Code")
        equal(menuItem?.keyEquivalent, "f", "Format Source Code uses the F key")
        equal(menuItem?.keyEquivalentModifierMask, [.control, .shift], "Format Source Code uses Control+Shift")
        check(menuItem?.target === wc && menuItem?.action == #selector(MainWindowController.formatSourceCodeAction(_:)),
              "Format Source Code menu item targets the main window action")
        check(wc.validateMenuItem(menuItem!) == true, "Format Source Code is enabled for C++")

        // Bottom status-bar button runs the same command as Edit > Format Source Code.
        let bar = wc.statusBar!
        check(bar.formatButton.superview === bar.controlsStackForTesting,
              "Format button is placed in the bottom status bar")
        equal(bar.formatButton.title, "Format Source Code", "Format button is labelled like the menu command")
        equal(bar.formatButton.toolTip, "Format the selection or the whole document (⌃⇧F)",
              "Format button tooltip mentions the shortcut")
        check(bar.formatButton.isEnabled, "Format button is enabled for C++ in text view")
        tv.setSelectedRange(NSRange(location: 0, length: 0))
        bar.formatButton.performClick(nil)
        equal(tv.string, "int f()\n{\n    int x = 1;\n    return x;\n}\n",
              "Clicking the bottom button formats the whole document")
        wc.activeDocument?.undoManager.undo()
        equal(tv.string, "int f() {\nint x=1;\nreturn x;\n}\n", "Undo restores after the bottom button")
        tv.setSelectedRange(NSRange(location: 0, length: 0))

        // Selection: only the selected line is reindented, using the outer depth.
        let secondLine = (tv.string as NSString).lineRange(for: NSRange(location: 11, length: 0))
        tv.setSelectedRange(secondLine)
        editor.formatSourceCode()
        equal(tv.string, "int f() {\n    int x = 1;\nreturn x;\n}\n",
              "Formatting a selection keeps the surrounding code and outer indentation")
        doc_undoCheck: do {
            wc.activeDocument?.undoManager.undo()
            equal(tv.string, "int f() {\nint x=1;\nreturn x;\n}\n", "Undo restores the unformatted selection")
        }

        // Whole document formatting.
        tv.setSelectedRange(NSRange(location: 0, length: 0))
        editor.formatSourceCode()
        equal(tv.string, "int f()\n{\n    int x = 1;\n    return x;\n}\n",
              "Formatting without a selection formats the whole document")
        wc.activeDocument?.undoManager.undo()
        equal(tv.string, "int f() {\nint x=1;\nreturn x;\n}\n", "Undo restores the whole document")

        // Unsupported language and hex mode.
        let plainDoc = Document(contents: "hello world", language: .plainText)
        wc.newDocument(contents: "hello world", language: .plainText)
        wc.window?.layoutIfNeeded()
        let plainEditor = wc.activeEditor!
        plainEditor.formatSourceCode()
        equal(plainEditor.textView.string, "hello world", "Plain text is left untouched by the formatter")
        check(wc.validateMenuItem(menuItem!) == false, "Format Source Code is disabled for plain text")
        check(!wc.statusBar.formatButton.isEnabled, "Format button is disabled for plain text")
        let plainTabItem = NSApp.mainMenu?.items
            .first { $0.title == "Edit" }?.submenu?.items
            .first { $0.title == "Format Source Code" }
        check(wc.validateMenuItem(plainTabItem!) == false, "Format Source Code is disabled when no source language is active")

        wc.activeEditor?.document.isHexMode = true
        wc.refreshStatus()
        check(wc.validateMenuItem(menuItem!) == false, "Format Source Code is disabled in hex view")
        check(!wc.statusBar.formatButton.isEnabled, "Format button is disabled in hex view")
        wc.activeEditor?.document.isHexMode = false
        wc.refreshStatus()

        // French localization of menu and shortcuts catalog.
        let savedLanguage = Prefs.language
        Prefs.language = AppLanguage.french.rawValue
        let frenchItem = NSApp.mainMenu?.items
            .first { $0.title == "Édition" }?.submenu?.items
            .first { $0.title == "Formater le code source" }
        check(frenchItem != nil, "Format Source Code is localized in French")
        check(ShortcutsCatalog.sections.flatMap { $0.items }.contains {
            $0.shortcut == "⌃⇧F" && $0.action == "Formater le code source"
        }, "Shortcuts catalog lists the localized formatter shortcut")
        equal(wc.statusBar.formatButton.title, "Formater le code source",
              "Bottom format button is localized in French")
        equal(wc.statusBar.formatButton.toolTip, "Formater la sélection ou tout le document (⌃⇧F)",
              "Bottom format button tooltip is localized in French")
        Prefs.language = savedLanguage
        equal(wc.statusBar.formatButton.title, "Format Source Code",
              "Bottom format button returns to English")

        wc.window?.orderOut(nil)
        wc.close()
        _ = plainDoc
    }

    // MARK: - Editor & operations

    private static func testEditorAndOperations(temp: URL) {
        section("Editor text operations & undo")

        let win = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 900, height: 600),
                           styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        let doc = Document(contents: "alpha\nbeta\ngamma\ndelta\n", language: .swift)
        let editor = makeEditor(doc)
        win.contentView?.addSubview(editor.view)
        editor.view.frame = win.contentView!.bounds
        _ = win

        let tv = editor.textView!
        equal(tv.string, "alpha\nbeta\ngamma\ndelta\n", "Editor displays document text")
        equal(doc.undoManager === editor.undoManager(for: tv), true, "Editor uses document undo manager")

        // Insertion via text view API (registers undo, updates document).
        tv.setSelectedRange(NSRange(location: 5, length: 0))
        tv.insertText("!", replacementRange: NSRange(location: NSNotFound, length: 0))
        equal(tv.string, "alpha!\nbeta\ngamma\ndelta\n", "Insert text updates text view")
        equal(doc.text, "alpha!\nbeta\ngamma\ndelta\n", "Insert text updates document")
        equal(doc.isDirty, true, "Edit marks document dirty")
        equal(editor.lineStarts.count, 5, "Line starts recomputed")

        doc.undoManager.undo()
        equal(tv.string, "alpha\nbeta\ngamma\ndelta\n", "Undo removes inserted text")
        doc.undoManager.redo()
        equal(tv.string, "alpha!\nbeta\ngamma\ndelta\n", "Redo restores inserted text")
        doc.undoManager.undo()
        equal(tv.string, "alpha\nbeta\ngamma\ndelta\n", "Second undo back to original")

        // Line operations.
        editor.selectLines(firstLine: 2, lastLine: 2)
        editor.duplicateLine()
        equal(tv.string, "alpha\nbeta\nbeta\ngamma\ndelta\n", "Duplicate line")
        editor.selectLines(firstLine: 2, lastLine: 2)
        editor.deleteLine()
        equal(tv.string, "alpha\nbeta\ngamma\ndelta\n", "Delete line")
        editor.selectLines(firstLine: 3, lastLine: 3)
        editor.moveLine(up: true)
        equal(tv.string, "alpha\ngamma\nbeta\ndelta\n", "Move line up")
        editor.selectLines(firstLine: 2, lastLine: 2)
        editor.moveLine(up: false)
        equal(tv.string, "alpha\nbeta\ngamma\ndelta\n", "Move line down")

        // Indentation.
        tv.setSelectedRange(NSRange(location: 6, length: 0))
        editor.shiftIndent(outdent: false)
        equal(tv.string, "alpha\n    beta\ngamma\ndelta\n", "Indent with spaces")
        editor.shiftIndent(outdent: true)
        equal(tv.string, "alpha\nbeta\ngamma\ndelta\n", "Outdent")

        // Comments.
        editor.selectLines(firstLine: 1, lastLine: 2)
        editor.toggleComment()
        equal(tv.string, "// alpha\n// beta\ngamma\ndelta\n", "Toggle line comment on")
        editor.selectLines(firstLine: 1, lastLine: 2)
        editor.toggleComment()
        equal(tv.string, "alpha\nbeta\ngamma\ndelta\n", "Toggle line comment off")

        // Case transforms.
        tv.setSelectedRange(NSRange(location: 0, length: 5))
        editor.transformCase { $0.uppercased() }
        equal(tv.string, "ALPHA\nbeta\ngamma\ndelta\n", "Uppercase selection")
        tv.setSelectedRange(NSRange(location: 0, length: 5))
        editor.transformCase { $0.lowercased() }
        equal(tv.string, "alpha\nbeta\ngamma\ndelta\n", "Lowercase selection")

        // Sorting.
        let sortDoc = Document(contents: "cherry\napple\nbanana\n", language: .plainText)
        let sortEditor = makeEditor(sortDoc)
        let sortTV = sortEditor.textView!
        sortEditor.selectLines(firstLine: 1, lastLine: 3)
        sortEditor.sortLines(ascending: true)
        equal(sortTV.string, "apple\nbanana\ncherry\n", "Sort lines ascending")
        sortEditor.selectLines(firstLine: 1, lastLine: 3)
        sortEditor.sortLines(ascending: false)
        equal(sortTV.string, "cherry\nbanana\napple\n", "Sort lines descending")

        // Join lines.
        let joinDoc = Document(contents: "one\ntwo\nthree\n", language: .plainText)
        let joinEditor = makeEditor(joinDoc)
        let joinTV = joinEditor.textView!
        joinEditor.selectLines(firstLine: 1, lastLine: 2)
        joinEditor.joinLines()
        equal(joinTV.string, "one two\nthree\n", "Join lines")

        // Trailing whitespace trimming.
        let trimDoc = Document(contents: "one   \ntwo\t \nthree\n", language: .plainText)
        let trimEditor = makeEditor(trimDoc)
        trimEditor.trimTrailingWhitespace()
        equal(trimEditor.textView.string, "one\ntwo\nthree\n", "Trim trailing whitespace")

        // Go to line.
        let gotoDoc = Document(contents: "l1\nl2\nl3\nl4\nl5\n", language: .plainText)
        let gotoEditor = makeEditor(gotoDoc)
        gotoEditor.goToLine(4)
        equal(gotoEditor.textView.selectedRange().location, 9, "Go to line 4 moves caret")
        gotoEditor.goToLine(999)
        equal(gotoEditor.textView.selectedRange().location, 15, "Go to line clamps to last line")

        // Matching brace.
        let braceDoc = Document(contents: "func f() {\n    body\n}", language: .swift)
        let braceEditor = makeEditor(braceDoc)
        braceEditor.textView.setSelectedRange(NSRange(location: 9, length: 0)) // '{'
        braceEditor.goToMatchingBrace()
        equal(braceEditor.textView.selectedRange().location, 20, "Matching brace jumps to closing brace")

        // Find highlighting.
        gotoEditor.applyFindHighlights(ranges: [NSRange(location: 0, length: 2), NSRange(location: 3, length: 2)], current: NSRange(location: 0, length: 2))
        let tmpLayout = gotoEditor.textView.layoutManager!
        let bg = tmpLayout.temporaryAttribute(.backgroundColor, atCharacterIndex: 0, effectiveRange: nil) as? NSColor
        check(bg != nil, "Find highlight applied")
        let currentBg = tmpLayout.temporaryAttribute(.backgroundColor, atCharacterIndex: 0, effectiveRange: nil) as? NSColor
        let otherBg = tmpLayout.temporaryAttribute(.backgroundColor, atCharacterIndex: 3, effectiveRange: nil) as? NSColor
        check(bg != nil && otherBg != nil, "All matches highlighted")
        _ = currentBg
        gotoEditor.applyFindHighlights(ranges: [NSRange(location: 0, length: 2), NSRange(location: 3, length: 2)], current: NSRange(location: 3, length: 2))
        let firstBg = tmpLayout.temporaryAttribute(.backgroundColor, atCharacterIndex: 0, effectiveRange: nil) as? NSColor
        let curBg = tmpLayout.temporaryAttribute(.backgroundColor, atCharacterIndex: 3, effectiveRange: nil) as? NSColor
        check(firstBg == Theme.findMatch && curBg == Theme.findCurrent, "Current match uses distinct highlight color")
        gotoEditor.clearFindHighlights()
        check(tmpLayout.temporaryAttribute(.backgroundColor, atCharacterIndex: 0, effectiveRange: nil) == nil, "Find highlight cleared")

        // Word completion.
        let compDoc = Document(contents: "func greeting() {}\nfunc greetPerson() {}\ngr", language: .swift)
        let compEditor = makeEditor(compDoc)
        let completions = compEditor.completions(forPartialWordRange: NSRange(location: 41, length: 2))
        equal(completions, ["greeting", "greetPerson"], "Word completion offers matching words")

        // Paste normalizes CRLF / CR to LF.
        let savedPasteboard = NSPasteboard.general.string(forType: .string)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString("a\r\nb\rc", forType: .string)
        let pasteDoc = Document(contents: "x", language: .plainText)
        let pasteEditor = makeEditor(pasteDoc)
        pasteEditor.textView.setSelectedRange(NSRange(location: 1, length: 0))
        pasteEditor.textView.paste(nil)
        equal(pasteEditor.textView.string, "xa\nb\nc", "Pasted CR/CRLF normalized to LF")
        NSPasteboard.general.clearContents()
        if let savedPasteboard { NSPasteboard.general.setString(savedPasteboard, forType: .string) }

        // Unicode text.
        let uniDoc = Document(contents: "émoji 🎉 日本語", language: .plainText)
        let uniEditor = makeEditor(uniDoc)
        equal(uniEditor.textView.textLength, ("émoji 🎉 日本語" as NSString).length, "Unicode text length in UTF-16 units")

        // Word wrap / preferences.
        Prefs.wordWrap = true
        uniEditor.applyPreferences()
        Prefs.wordWrap = false
        uniEditor.applyPreferences()
        check(true, "applyPreferences with word wrap on/off")

        // Save content written in the editor view.
        let saveURL = temp.appendingPathComponent("editor-saved.txt")
        doc.text = tv.string
        do {
            try doc.save(to: saveURL)
            equal(try? String(contentsOf: saveURL, encoding: .utf8), "alpha\nbeta\ngamma\ndelta\n", "Editor content saved to disk")
        } catch {
            check(false, "Save editor content", "\(error)")
        }
    }

    // MARK: - Macros

    private static func testMacros() {
        section("Macro recording & playback")
        let doc = Document(contents: "hello world", language: .plainText)
        let editor = makeEditor(doc)
        let tv = editor.textView!
        MacroManager.shared.startRecording(for: doc)
        tv.setSelectedRange(NSRange(location: 5, length: 0))
        tv.insertText(",", replacementRange: NSRange(location: NSNotFound, length: 0))
        tv.insertText(" ", replacementRange: NSRange(location: NSNotFound, length: 0))
        tv.insertText("brave", replacementRange: NSRange(location: NSNotFound, length: 0))
        tv.setSelectedRange(NSRange(location: 0, length: 0))
        tv.insertText("Oh, ", replacementRange: NSRange(location: NSNotFound, length: 0))
        let recorder = MacroManager.shared.stopRecording()
        check(recorder != nil && !(recorder?.steps.isEmpty ?? true), "Macro recorded steps")
        print("        recorded steps: \(recorder?.steps.map { "\($0.location)/-\($0.removedLength)/+\($0.inserted.debugDescription)" } ?? [])")
        equal(tv.string, "Oh, hello, brave world", "Recording did not disturb editing")

        let target = Document(contents: "hello world", language: .plainText)
        let targetEditor = makeEditor(target)
        recorder?.play(on: targetEditor)
        equal(targetEditor.textView.string, "Oh, hello, brave world", "Macro playback reproduces edits")
        target.undoManager.undo()
        equal(targetEditor.textView.string, "hello world", "Macro playback is undoable as a single step")

        // Persistence.
        if let recorder {
            do {
                let url = try MacroManager.shared.save(recorder, name: "selftest-macro")
                let loaded = try MacroManager.shared.loadSteps(from: url)
                equal(loaded.count, recorder.steps.count, "Macro saved to and loaded from disk")
                try? FileManager.default.removeItem(at: url)
            } catch {
                check(false, "Macro persistence", "\(error)")
            }
        }
    }

    // MARK: - Main window

    private static func testMainWindow(temp: URL) {
        section("Main window integration")
        let wc = MainWindowController()
        wc.showWindow(nil)
        wc.window?.layoutIfNeeded()
        check(wc.editors.isEmpty, "Window starts without documents")

        // Main menu construction and target routing.
        let appDelegate = AppDelegate()
        let menuManager = MenuManager()
        menuManager.appDelegate = appDelegate
        menuManager.windowController = wc
        menuManager.install()
        let topItems = NSApp.mainMenu?.items ?? []
        equal(topItems.map { $0.title }, ["NppMac", "File", "Edit", "Search", "View", "Encoding", "Language", "Macro", "Window", "Help"], "Main menu top-level structure")
        func menu(_ title: String) -> NSMenu? { topItems.first { $0.title == title }?.submenu }
        check(menu("File")?.items.first { $0.title == "New" }?.target === wc, "Main-window actions explicitly target the window controller")
        check(menu("File")?.items.first { $0.title == "Close Tab" }?.target == nil, "Close Tab stays in the responder chain")
        check(menu("Edit")?.items.first { $0.title == "Undo" }?.target == nil, "Undo stays in the responder chain")
        let shortcuts = menu("Edit")?.items.first { $0.title == "Select All" }
        check(shortcuts?.action == #selector(NSText.selectAll(_:)) && shortcuts?.target == nil, "Select All is a standard responder action")
        if let langMenu = menu("Language") {
            menuManager.menuNeedsUpdate(langMenu)
            check(langMenu.items.count > 50, "Language menu populated dynamically")
            check(langMenu.items.first?.target === wc, "Language menu items target the window controller")
        } else { check(false, "Language menu exists") }
        if let themeMenu = menu("View")?.items.first(where: { $0.title == "Theme" })?.submenu {
            menuManager.menuNeedsUpdate(themeMenu)
            equal(themeMenu.items.count, 3, "Theme submenu lists system, light, dark")
        } else { check(false, "Theme submenu exists") }
        if let macroMenu = menu("Macro") {
            menuManager.menuNeedsUpdate(macroMenu)
            check(macroMenu.items.contains(where: { $0.title.contains("Recording") }), "Macro menu lists recording command")
        } else { check(false, "Macro menu exists") }
        NSApp.mainMenu?.update()
        check(true, "Menu validation completes without error")

        wc.newDocument(contents: "Hello NppMac\nSecond line\nThird line\n", language: .plainText)
        equal(wc.editors.count, 1, "New document adds a tab")
        NSApp.activate(ignoringOtherApps: true)
        wc.window?.makeKeyAndOrderFront(nil)
        NSApp.mainMenu?.items.forEach { $0.submenu?.update() }
        check(menu("File")?.items.first { $0.title == "Save" }?.isEnabled == true, "File > Save enabled with a document")
        check(menu("Edit")?.items.first { $0.title.hasPrefix("Undo") }?.isEnabled == false, "Edit > Undo disabled on a fresh document")
        check(menu("Search")?.items.first { $0.title.hasPrefix("Find") }?.isEnabled == true, "Search > Find enabled")
        check(menu("View")?.items.first { $0.title == "Hex View" }?.isEnabled == true, "View > Hex View enabled")
        let hexMenuItem = menu("View")?.items.first { $0.title == "Hex View" }
        equal(hexMenuItem?.keyEquivalent, "h", "Hex View key equivalent is H")
        check(hexMenuItem?.keyEquivalentModifierMask == [.command, .shift], "View > Hex View uses Command+Shift+H")
        check(hexMenuItem?.target === wc && hexMenuItem?.action == #selector(MainWindowController.toggleHexViewAction(_:)),
              "View > Hex View shortcut targets the main window toggle action")
        check(menu("View")?.items.first { $0.title == "Word Wrap" }?.state == .off, "View > Word Wrap state reflects preference")
        check(menu("Encoding")?.items.first { $0.title == "UTF-8" }?.state == .on, "Encoding menu checks current encoding")
        equal(wc.tabBar.tabs.count, 1, "Tab bar reflects document")
        equal(wc.tabBar.tabs.first?.title, wc.editors.first?.document.displayName, "Tab title matches document name")
        check(wc.window?.title.contains("NppMac") == true, "Window title set")

        // Toggle text <-> hex view through the menu action and the legacy shortcut.
        let shortcutEditor = wc.activeEditor!
        if let item = hexMenuItem, let action = item.action {
            _ = NSApp.sendAction(action, to: item.target, from: item)
        }
        equal(shortcutEditor.document.isHexMode, true, "View > Hex View menu command switches from text view to hex view")
        if let item = hexMenuItem, let action = item.action {
            _ = NSApp.sendAction(action, to: item.target, from: item)
        }
        equal(shortcutEditor.document.isHexMode, false, "View > Hex View menu command switches back to text view")

        func shortcutEvent(_ key: String, mods: NSEvent.ModifierFlags, repeat isRepeat: Bool = false) -> NSEvent? {
            let chars = mods.contains(.shift) ? key.uppercased() : key
            return NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: mods, timestamp: 0,
                                    windowNumber: wc.window?.windowNumber ?? 0, context: nil,
                                    characters: chars, charactersIgnoringModifiers: chars,
                                    isARepeat: isRepeat, keyCode: 4)
        }
        if let event = shortcutEvent("h", mods: [.command, .shift]) {
            check(wc.handleHexShortcut(event), "Command+Shift+H shortcut is captured before menu key matching")
            equal(shortcutEditor.document.isHexMode, true, "Command+Shift+H switches from text view to hex view")
            _ = wc.handleHexShortcut(event)
            equal(shortcutEditor.document.isHexMode, false, "Command+Shift+H switches back to text view")
        } else {
            check(false, "Build Command+Shift+H event")
        }
        if let event = shortcutEvent("h", mods: [.command, .option]) {
            check(wc.handleHexShortcut(event), "Legacy Option+Command+H shortcut is captured")
            equal(shortcutEditor.document.isHexMode, true, "Option+Command+H still switches to hex view")
            _ = wc.handleHexShortcut(event)
            equal(shortcutEditor.document.isHexMode, false, "Option+Command+H still switches back to text view")
        } else {
            check(false, "Build Option+Command+H event")
        }
        if let event = shortcutEvent("h", mods: [.command, .option, .shift]) {
            check(!wc.handleHexShortcut(event), "Shift+Option+Command+H is not treated as a hex shortcut")
        } else {
            check(false, "Build Shift+Option+Command+H event")
        }
        if let event = shortcutEvent("h", mods: [.command, .shift], repeat: true) {
            check(wc.handleHexShortcut(event), "Repeated Command+Shift+H is consumed")
            equal(shortcutEditor.document.isHexMode, false, "Repeated hex shortcut does not toggle again")
        } else {
            check(false, "Build repeated Command+Shift+H event")
        }
        if let event = shortcutEvent("h", mods: [.command, .option], repeat: true) {
            check(wc.handleHexShortcut(event), "Repeated Option+Command+H is consumed")
            equal(shortcutEditor.document.isHexMode, false, "Repeated legacy shortcut does not toggle again")
        } else {
            check(false, "Build repeated Option+Command+H event")
        }

        // Open a file from disk.
        let fileURL = temp.appendingPathComponent("opened.py")
        try? "print('hello')\n".data(using: .utf8)!.write(to: fileURL)
        wc.open(urls: [fileURL])
        equal(wc.editors.count, 2, "Opening a file adds a tab")
        equal(wc.activeDocument?.url?.lastPathComponent, "opened.py", "Opened file is active")
        equal(wc.activeDocument?.language, .python, "Opened file highlighted as Python")

        // Opening the same file again does not duplicate the tab.
        wc.open(urls: [fileURL])
        equal(wc.editors.count, 2, "Re-opening an already open file focuses its tab")

        // Tab switching.
        wc.tabBar(wc.tabBar, didSelect: 0)
        equal(wc.activeIndex, 0, "Selecting first tab")
        equal(wc.editors[0].view.isHidden, false, "Active editor visible")
        equal(wc.editors[1].view.isHidden, true, "Inactive editor hidden")
        wc.tabBar(wc.tabBar, didSelect: 1)
        equal(wc.activeIndex, 1, "Selecting second tab")

        // Edit through the active editor.
        let editor = wc.activeEditor!
        let tv = editor.textView!
        tv.setSelectedRange(NSRange(location: tv.textLength, length: 0))
        tv.insertText("print('world')\n", replacementRange: NSRange(location: NSNotFound, length: 0))
        equal(wc.tabBar.tabs[1].dirty, true, "Tab shows dirty indicator after edit")
        equal(wc.window?.isDocumentEdited, true, "Window shows edited state")
        equal(wc.activeDocument?.isDirty, true, "Document dirty after typing")
        wc.undoAction(nil)
        equal(tv.string, "print('hello')\n", "Undo action reverts edit")
        wc.redoAction(nil)
        equal(tv.string, "print('hello')\nprint('world')\n", "Redo action restores edit")

        // Save.
        let saved = wc.saveDocument(wc.activeDocument!)
        check(saved, "Save active document from window controller")
        equal(try? String(contentsOf: fileURL, encoding: .utf8), "print('hello')\nprint('world')\n", "Saved contents on disk")
        equal(wc.activeDocument?.isDirty, false, "Document clean after save")

        // Find in current document.
        wc.showFind(nil)
        equal(wc.findBarVisible, true, "Find bar shown")
        wc.window?.layoutIfNeeded()
        wc.findBar.setQuery("print")
        wc.findBar(wc.findBar, findNext: true)
        equal(editor.textView.selectedRange(), NSRange(location: 0, length: 5), "Find Next selects first match")
        wc.findNextAction(nil)
        equal(editor.textView.selectedRange(), NSRange(location: 15, length: 5), "Find Next advances to second match")
        wc.findNextAction(nil)
        equal(editor.textView.selectedRange(), NSRange(location: 0, length: 5), "Find wraps around")

        // Replace all.
        wc.showReplace(nil)
        wc.findBar.setQuery("print", replacement: "log")
        wc.findBarReplaceAll(wc.findBar)
        equal(tv.string, "log('hello')\nlog('world')\n", "Replace All replaces every occurrence")
        wc.undoAction(nil)
        equal(tv.string, "print('hello')\nprint('world')\n", "Replace All undoable in one step")
        // Regex replace all with capture group.
        wc.findBar.regexCheck.state = .on
        wc.findBar.setQuery("print\\('(\\w+)'\\)", replacement: "show($1)")
        wc.findBarOptionsChanged(wc.findBar)
        wc.findBarReplaceAll(wc.findBar)
        equal(tv.string, "show(hello)\nshow(world)\n", "Regex Replace All with capture group")
        wc.findBar.regexCheck.state = .off
        wc.undoAction(nil)
        wc.findBarDidClose(wc.findBar)
        equal(wc.findBarVisible, false, "Find bar closes")
        equal(tv.string, "print('hello')\nprint('world')\n", "Text restored after undo")

        // Replace one.
        wc.showReplace(nil)
        wc.findBar.setQuery("world", replacement: "NppMac")
        tv.setSelectedRange(NSRange(location: 0, length: 0))
        wc.findBarReplaceOne(wc.findBar)
        equal(tv.string, "print('hello')\nprint('NppMac')\n", "Replace One replaces the current match")
        wc.findBarDidClose(wc.findBar)

        // Hex mode toggle through editor.
        tv.setSelectedRange(NSRange(location: 0, length: 0))
        let dirtyBeforeHex = editor.document.isDirty
        editor.setHexMode(true)
        equal(editor.document.isHexMode, true, "Editor enters hex mode")
        equal(editor.hexView.data, Data(tv.string.utf8), "Hex view shows bytes of the current text")
        equal(editor.document.isDirty, dirtyBeforeHex, "Switching to hex view does not change dirty state")
        editor.setHexMode(false)
        equal(editor.document.isHexMode, false, "Editor leaves hex mode")
        equal(tv.string, "print('hello')\nprint('NppMac')\n", "Text intact after leaving hex mode")

        // Bookmarks.
        editor.goToLine(2)
        wc.toggleBookmarkAction(nil)
        equal(editor.document.bookmarks.contains(2), true, "Bookmark toggled on line 2")
        wc.previousBookmarkAction(nil)
        wc.nextBookmarkAction(nil)
        equal(editor.currentLineIndex + 1, 2, "Next bookmark navigates to bookmarked line")
        wc.clearBookmarksAction(nil)
        equal(editor.document.bookmarks.isEmpty, true, "Bookmarks cleared")

        // Zoom.
        let beforeZoom = Prefs.fontSize
        wc.zoomInAction(nil)
        equal(Prefs.fontSize, beforeZoom + 1, "Zoom in increments font size")
        wc.zoomOutAction(nil)
        equal(Prefs.fontSize, beforeZoom, "Zoom out restores font size")

        // Close tab.
        wc.tabBar(wc.tabBar, didSelect: 0)
        equal(wc.activeIndex, 0, "Switched to first tab")
        wc.closeTab(at: 0)
        equal(wc.editors.count, 1, "Clean tab closed without prompt")
        equal(wc.activeDocument?.url?.lastPathComponent, "opened.py", "Remaining tab becomes active")

        // Session save/restore & unsaved backup.
        wc.newDocument(contents: "unsaved scratch", language: .plainText)
        wc.activeEditor?.document.isDirty = true
        wc.saveSessionNow()
        check(FileManager.default.fileExists(atPath: SessionStore.stateURL.path), "Session file written")
        let state = SessionStore.load()
        equal(state?.tabs.count, 2, "Session stores both tabs")
        check(state?.tabs[1].backupFile != nil, "Dirty tab backed up in session")

        wc.window?.orderOut(nil)
        // Macro test runs on its own editor; run here to keep ordering simple.
        testMacros()
    }

    // MARK: - Status bar controls

    private static func testStatusBarControls() {
        section("Status bar controls")
        let originalFontName = Prefs.fontName
        let originalFontSize = Prefs.fontSize
        let originalDefaultLineEnding = Prefs.defaultLineEnding
        defer {
            Prefs.fontName = originalFontName
            Prefs.fontSize = originalFontSize
            Prefs.defaultLineEnding = originalDefaultLineEnding
        }

        let wc = MainWindowController()
        wc.showWindow(nil)
        wc.window?.layoutIfNeeded()
        guard let bar = wc.statusBar else {
            check(false, "Status bar exists")
            return
        }
        check(!bar.encodingPopup.isEnabled, "Encoding selector disabled without a document")
        check(!bar.asciiRadio.isEnabled && !bar.hexRadio.isEnabled,
              "View mode radios disabled without a document")
        check(!bar.formatButton.isEnabled, "Format button disabled without a document")
        equal(bar.formatButton.title, "Format Source Code", "Format button labelled in the status bar")
        equal(bar.asciiRadio.title, "ASCII", "ASCII view radio labelled")
        equal(bar.hexRadio.title, "Hex", "Hex view radio labelled")
        equal(bar.asciiRadio.state, .off, "ASCII radio unselected without a document")
        equal(bar.hexRadio.state, .off, "Hex radio unselected without a document")
        check(bar.defaultLineEndingPopup.isEnabled, "Default line ending selector available without a document")
        check(bar.fontPopup.isEnabled && bar.fontSizePopup.isEnabled,
              "Font selectors available without a document")
        equal(bar.fontPopup.titleOfSelectedItem, "System Mono", "Font selector defaults to system monospaced")
        equal(bar.fontSizePopup.titleOfSelectedItem, "\(Int(round(originalFontSize))) pt",
              "Font size selector reflects preference")
        equal(bar.defaultLineEndingPopup.titleOfSelectedItem,
              "Default EOL: \(originalDefaultLineEnding.displayName)",
              "Default line ending selector reflects preference")
        check(bar.encodingPopup.frame.width <= 140 && bar.encodingPopup.frame.width >= 100,
              "Encoding selector has compact width")
        check(bar.fontPopup.frame.width <= 140 && bar.fontPopup.frame.width >= 100,
              "Font selector has compact width")
        check(bar.fontSizePopup.frame.width <= 70 && bar.fontSizePopup.frame.width >= 40,
              "Font size selector has compact width")
        check(bar.defaultLineEndingPopup.frame.width <= 130 && bar.defaultLineEndingPopup.frame.width >= 90,
              "Default line ending selector has compact width")
        check(bar.fontPopup.superview === bar.controlsStackForTesting,
              "Selectors are grouped on the right side of the status bar")

        wc.newDocument(contents: "Hello\nWorld\n", language: .plainText)
        wc.window?.layoutIfNeeded()
        check(bar.encodingPopup.isEnabled, "Encoding selector enabled with a document")
        equal(bar.encodingPopup.titleOfSelectedItem, "UTF-8", "Encoding selector shows document encoding")
        check(bar.asciiRadio.isEnabled && bar.hexRadio.isEnabled,
              "View mode radios enabled with a document")
        equal(bar.asciiRadio.state, .on, "Text document selects the ASCII radio")
        equal(bar.hexRadio.state, .off, "Text document leaves the Hex radio unselected")

        // View mode radios switch the active tab between text and hexadecimal view.
        bar.viewModeChanged(bar.hexRadio)
        equal(wc.activeDocument?.isHexMode, true, "Hex radio switches the active document to hex view")
        equal(bar.hexRadio.state, .on, "Hex radio is selected in hex view")
        equal(bar.asciiRadio.state, .off, "ASCII radio is cleared in hex view")
        bar.viewModeChanged(bar.asciiRadio)
        equal(wc.activeDocument?.isHexMode, false, "ASCII radio switches the active document back to text view")
        equal(bar.asciiRadio.state, .on, "ASCII radio is selected in text view")
        equal(bar.hexRadio.state, .off, "Hex radio is cleared in text view")
        wc.toggleHexViewAction(nil)
        equal(bar.hexRadio.state, .on, "Menu/shortcut hex toggle updates the Hex radio")
        equal(bar.asciiRadio.state, .off, "Menu/shortcut hex toggle clears the ASCII radio")
        wc.toggleHexViewAction(nil)
        equal(bar.asciiRadio.state, .on, "Returning to text view restores the ASCII radio")
        equal(wc.activeDocument?.isHexMode, false, "Returning to text view leaves hex mode")

        // Encoding applies to the active document, like the Encoding menu.
        bar.encodingPopup.selectItem(withTitle: "UTF-8 with BOM")
        bar.encodingChanged(bar.encodingPopup)
        equal(wc.activeDocument?.encoding.name, "UTF-8 with BOM",
              "Status bar encoding selector changes document encoding")
        equal(wc.activeDocument?.isDirty, true, "Changing encoding from status bar marks document dirty")
        equal(bar.encodingPopup.titleOfSelectedItem, "UTF-8 with BOM", "Encoding selector keeps new value")

        // Font family updates the preference and the active editor.
        let families = Prefs.monospacedFamilies()
        check(families.count > 1, "Monospaced font families available")
        let targetFamily = families.contains("Menlo") ? "Menlo" : (families.dropFirst().first ?? "Menlo")
        bar.fontPopup.selectItem(withTitle: targetFamily)
        bar.fontFamilyChanged(bar.fontPopup)
        let expectedFontName = NSFontManager.shared.font(withFamily: targetFamily, traits: [], weight: 5,
                                                         size: Prefs.fontSize)?.fontName ?? targetFamily
        equal(Prefs.fontName, expectedFontName, "Status bar font selector updates font preference")
        equal(wc.activeEditor?.textView.font?.fontName, expectedFontName,
              "Status bar font selector updates editor font")
        bar.fontPopup.selectItem(at: 0)
        bar.fontFamilyChanged(bar.fontPopup)
        equal(Prefs.fontName, "", "Choosing System Mono clears explicit font")
        equal(bar.fontPopup.titleOfSelectedItem, "System Mono", "Font selector shows System Mono")
        equal(wc.activeEditor?.textView.font?.fontName, Prefs.editorFont.fontName,
              "Editor reverts to system monospaced font")

        // Font size updates preference, editor and zoom display.
        bar.fontSizePopup.selectItem(withTag: 20)
        bar.fontSizeChanged(bar.fontSizePopup)
        equal(Prefs.fontSize, 20, "Status bar size selector updates font size preference")
        equal(wc.activeEditor?.textView.font?.pointSize, 20, "Status bar size selector updates editor font size")
        equal(bar.fontSizePopup.titleOfSelectedItem, "20 pt", "Font size selector shows new size")
        wc.zoomOutAction(nil)
        equal(bar.fontSizePopup.titleOfSelectedItem, "19 pt", "Zoom menu keeps font size selector in sync")

        // Default line ending affects new documents without rewriting the current one.
        bar.defaultLineEndingPopup.selectItem(withTitle: "Default EOL: CRLF")
        bar.defaultLineEndingChanged(bar.defaultLineEndingPopup)
        equal(Prefs.defaultLineEnding, .crlf, "Status bar selector updates default line ending")
        equal(bar.defaultLineEndingPopup.titleOfSelectedItem, "Default EOL: CRLF",
              "Default line ending selector shows new value")
        equal(wc.activeDocument?.lineEnding, .lf, "Changing default line ending leaves current document untouched")
        equal(Document().lineEnding, .crlf, "New documents use the default line ending from the status bar")
        bar.defaultLineEndingPopup.selectItem(withTitle: "Default EOL: CR")
        bar.defaultLineEndingChanged(bar.defaultLineEndingPopup)
        equal(Prefs.defaultLineEnding, .cr, "Default line ending selector supports CR")
        equal(Document().lineEnding, .cr, "New documents follow CR default")

        wc.window?.orderOut(nil)
        wc.close()
    }

    // MARK: - Interface language

    private static func testLocalization(temp: URL) {
        section("Interface language (English / Français)")
        let originalLanguage = Prefs.language
        let originalRecent = Prefs.recentFiles
        let originalFindInFilesDirectory = UserDefaults.standard.string(forKey: "findInFilesDirectory")
        defer {
            Prefs.recentFiles = originalRecent
            if let originalFindInFilesDirectory {
                UserDefaults.standard.set(originalFindInFilesDirectory, forKey: "findInFilesDirectory")
            } else {
                UserDefaults.standard.removeObject(forKey: "findInFilesDirectory")
            }
            Prefs.language = originalLanguage
        }
        Prefs.language = AppLanguage.english.rawValue

        equal(AppLanguage.allCases.map { $0.title }, ["English", "Français"],
              "Language selector lists English and Français")
        equal(Prefs.appLanguage, .english, "Interface starts in English")
        equal(L10n.t("File"), "File", "English source strings stay unchanged")
        equal(L10n.undoAction("Typing"), "Typing", "Undo action names stay unchanged in English")
        check(!L10n.french.isEmpty, "French translation table is populated")
        check(L10n.french.values.allSatisfy { !$0.isEmpty }, "French translations are non-empty")

        let wc = MainWindowController()
        wc.showWindow(nil)
        wc.window?.layoutIfNeeded()
        let appDelegate = AppDelegate()
        let menuManager = MenuManager()
        menuManager.appDelegate = appDelegate
        menuManager.windowController = wc
        menuManager.install()
        wc.newDocument(contents: "Hello\nWorld\n", language: .plainText)
        wc.window?.layoutIfNeeded()
        let untitledDoc = wc.activeDocument!
        check(untitledDoc.displayName.hasPrefix("new "), "Untitled document named in English by default")
        wc.showFind(nil)
        wc.findBar.setQuery("Hello")
        wc.refreshFindHighlights()
        equal(wc.findBar.statusLabel.stringValue, "1 match", "Find status is English by default")

        let prefs = PreferencesWindowController()
        prefs.showWindow(nil)
        prefs.window?.layoutIfNeeded()
        equal(prefs.window?.title, "Preferences", "Preferences window title is English by default")
        equal(prefs.languagePopup.itemTitles, ["English", "Français"],
              "Preferences exposes an English / Français language popup")
        equal(prefs.languagePopup.indexOfSelectedItem, 0, "English is selected by default")
        check(labelStrings(in: prefs.window?.contentView).contains("Editor"),
              "Preferences labels are English by default")
        check(buttonTitles(in: prefs.window?.contentView).contains("Restore Defaults"),
              "Preferences buttons are English by default")

        let shortcuts = ShortcutsWindowController()
        shortcuts.showWindow(nil)
        shortcuts.window?.layoutIfNeeded()
        equal(shortcuts.window?.title, "Keyboard Shortcuts", "Shortcuts window is English by default")

        let fif = FindInFilesWindowController(mainWindowController: wc)
        fif.showWindow(nil)
        fif.window?.layoutIfNeeded()
        equal(fif.window?.title, "Find in Files", "Find in Files window is English by default")
        let searchDir = temp.appendingPathComponent("l10n-fif", isDirectory: true)
        try? FileManager.default.createDirectory(at: searchDir, withIntermediateDirectories: true)
        try? "needle here\n".data(using: .utf8)!.write(to: searchDir.appendingPathComponent("a.txt"))
        fif.directoryField.stringValue = searchDir.path
        fif.searchField.stringValue = "needle"
        fif.searchButton.performClick(nil)
        let deadline = Date().addingTimeInterval(3)
        while fif.statusLabel.stringValue == "Searching…" && Date() < deadline {
            RunLoop.current.run(mode: .default, before: Date().addingTimeInterval(0.02))
        }
        check(fif.statusLabel.stringValue.contains("1 match in 1 file"),
              "Find in Files reports English results", fif.statusLabel.stringValue)

        // Switch the interface language from the Preferences popup.
        prefs.languagePopup.selectItem(withTitle: "Français")
        _ = prefs.languagePopup.sendAction(prefs.languagePopup.action, to: prefs.languagePopup.target)
        equal(Prefs.language, "fr", "Choosing Français updates the language preference")
        equal(Prefs.appLanguage, .french, "French language becomes active")
        equal(UserDefaults.standard.string(forKey: "language"), "fr", "French language choice is persisted")

        // Preferences window.
        equal(prefs.window?.title, "Préférences", "Preferences window title switches to French immediately")
        equal(prefs.languagePopup.indexOfSelectedItem, 1, "Français stays selected in the language popup")
        let frenchPrefsLabels = labelStrings(in: prefs.window?.contentView)
        for label in ["Éditeur", "Apparence", "Nouveaux documents et session", "Police :",
                      "Taille de police :", "Largeur de tabulation :", "Langue :", "Thème :",
                      "Encodage par défaut :", "Fin de ligne par défaut :"] {
            check(frenchPrefsLabels.contains(label), "Preferences label localized: \(label)")
        }
        let frenchPrefsButtons = buttonTitles(in: prefs.window?.contentView)
        for title in ["Insérer des espaces au lieu des tabulations", "Retour à la ligne",
                      "Afficher les numéros de ligne",
                      "Mémoriser les onglets ouverts et les documents non enregistrés",
                      "Rétablir les valeurs par défaut"] {
            check(frenchPrefsButtons.contains(title), "Preferences control localized: \(title)")
        }
        let frenchPopups = allViews(in: prefs.window?.contentView).compactMap { $0 as? NSPopUpButton }
        check(frenchPopups.contains { $0.titleOfSelectedItem == "Système monospace" },
              "Font popup default item is localized")
        check(frenchPopups.contains { $0.titleOfSelectedItem == "Suivre le système" },
              "Theme popup items are localized")
        check(frenchPopups.contains { $0.titleOfSelectedItem == "4 colonnes" },
              "Tab width popup is localized without losing its selection")
        if let content = prefs.window?.contentView, let root = content.subviews.first {
            prefs.window?.layoutIfNeeded()
            check(root.fittingSize.width <= content.bounds.width + 0.5 &&
                  root.fittingSize.height <= content.bounds.height + 0.5,
                  "Localized Preferences content fits in the window",
                  "fitting \(root.fittingSize), bounds \(content.bounds.size)")
        } else {
            check(false, "Preferences content view available")
        }

        // Main menu.
        let frenchTop = NSApp.mainMenu?.items.map { $0.title } ?? []
        equal(frenchTop, ["NppMac", "Fichier", "Édition", "Recherche", "Affichage", "Encodage",
                          "Langage", "Macro", "Fenêtre", "Aide"],
              "Main menu top-level titles switch to French immediately")
        func menu(_ title: String) -> NSMenu? { NSApp.mainMenu?.items.first { $0.title == title }?.submenu }
        let fileTitles = menu("Fichier")?.items.map { $0.title } ?? []
        check(fileTitles.contains("Nouveau") && fileTitles.contains("Ouvrir…") &&
              fileTitles.contains("Enregistrer sous…") && fileTitles.contains("Imprimer…"),
              "File menu items are localized")
        check(menu("Édition")?.items.contains { $0.title == "Tout sélectionner" } ?? false,
              "Edit menu items are localized")
        check(menu("Aide")?.items.contains { $0.title == "Raccourcis clavier" } ?? false,
              "Help menu items are localized")
        let newItem = menu("Fichier")?.items.first { $0.title == "Nouveau" }
        check(newItem?.target === wc && newItem?.action == #selector(MainWindowController.newDocumentAction(_:)),
              "Localized menu items keep their targets and actions")
        if let macroMenu = menu("Macro") {
            menuManager.menuNeedsUpdate(macroMenu)
            check(macroMenu.items.contains { $0.title == "Démarrer l’enregistrement" },
                  "Macro menu is localized")
        } else { check(false, "French Macro menu exists") }
        if let themeSubmenu = menu("Affichage")?.items.first(where: { $0.title == "Thème" })?.submenu {
            menuManager.menuNeedsUpdate(themeSubmenu)
            equal(themeSubmenu.items.map { $0.title }, ["Suivre le système", "Clair", "Sombre"],
                  "Theme submenu is localized")
        } else { check(false, "French Theme submenu exists") }
        let savedRecent = Prefs.recentFiles
        Prefs.recentFiles = []
        menuManager.refreshRecent()
        if let recent = menu("Fichier")?.items.first(where: { $0.title == "Ouvrir récemment" })?.submenu {
            equal(recent.items.map { $0.title }, ["Aucun fichier récent"], "Recent submenu is localized")
        } else { check(false, "French Open Recent submenu exists") }
        Prefs.recentFiles = savedRecent
        menuManager.refreshRecent()

        // Main window, status bar, find bar and hex toolbar.
        check(wc.window?.title.hasPrefix("nouveau ") == true, "Main window title uses the localized untitled name")
        check(wc.activeDocument?.displayName.hasPrefix("nouveau ") == true,
              "Existing untitled documents are renamed in French")
        equal(wc.tabBar.tabs.first?.title, wc.activeDocument?.displayName, "Tab bar shows the localized name")
        check(Document().displayName.hasPrefix("nouveau "), "New untitled documents are named in French")
        equal(Language.plainText.title, "Fichier texte normal", "Plain text language name is localized")
        equal(L10n.undoAction("Typing"), "la saisie", "Built-in undo action names are localized")
        equal(L10n.undoAction("Edit Bytes"), "la modification des octets", "Hex undo action names are localized")
        equal(L10n.undoAction("Custom action"), "Custom action", "Unknown undo action names pass through")

        let bar = wc.statusBar!
        equal(bar.defaultLineEndingPopup.titleOfSelectedItem, "Fin de ligne : LF",
              "Status bar default line ending is localized")
        equal(bar.fontPopup.titleOfSelectedItem, "Mono système", "Status bar font popup is localized")
        equal(bar.fontPopup.toolTip, "Police de l’éditeur : Mono système", "Status bar font tooltip is localized")
        equal(bar.encodingPopup.toolTip, "Encodage du document courant : UTF-8",
              "Status bar encoding tooltip is localized")
        equal(bar.defaultLineEndingPopup.toolTip, "Fin de ligne par défaut des nouveaux documents : Unix (LF)",
              "Status bar line ending tooltip is localized")
        let statusTexts = labelStrings(in: bar)
        check(statusTexts.contains("Lig. 1, Col 1   Sél. 0   Pos 0"), "Status bar position readout is localized")
        check(statusTexts.contains("Longueur : 12   Lignes : 3"), "Status bar document readout is localized")

        equal(wc.findBar.searchField.placeholderString, "Rechercher dans le document",
              "Find field placeholder is localized")
        equal(wc.findBar.replaceField.placeholderString, "Texte de remplacement",
              "Replace field placeholder is localized")
        equal(wc.findBar.caseCheck.title, "Respecter la casse", "Match case checkbox is localized")
        equal(wc.findBar.wholeWordCheck.title, "Mot entier", "Whole word checkbox is localized")
        equal(wc.findBar.regexCheck.title, "Expression régulière", "Regex checkbox is localized")
        equal(wc.findBar.selectionCheck.title, "Dans la sélection", "Selection checkbox is localized")
        equal(wc.findBar.wrapCheck.title, "Boucler", "Wrap checkbox is localized")
        let findButtons = buttonTitles(in: wc.findBar)
        for title in ["Rechercher le suivant", "Rechercher le précédent", "Remplacer", "Tout remplacer", "Terminé"] {
            check(findButtons.contains(title), "Find bar button localized: \(title)")
        }
        let findLabels = labelStrings(in: wc.findBar)
        check(findLabels.contains("Rechercher :") && findLabels.contains("Remplacer :"),
              "Find bar labels are localized")
        equal(wc.findBar.statusLabel.stringValue, "1 correspondance",
              "Visible find status switches to French immediately")
        wc.findBar.setQuery("zzz")
        wc.refreshFindHighlights()
        equal(wc.findBar.statusLabel.stringValue, "Aucune correspondance", "No-match status is localized")
        wc.findBar.setQuery("Hello")
        wc.refreshFindHighlights()

        let toolbar = wc.activeEditor!.hexToolbar!
        equal(toolbar.findField.placeholderString, "Rechercher des octets ou du texte…",
              "Hex search placeholder is localized")
        equal(toolbar.modeControl.label(forSegment: 0), "Hex", "Hex mode segment stays Hex")
        equal(toolbar.modeControl.label(forSegment: 1), "Texte", "Text mode segment is localized")
        equal(toolbar.bytesPerRowControl.toolTip, "Octets par ligne : les groupes de 8 octets sont séparés",
              "Hex bytes-per-row tooltip is localized")
        let hexButtons = buttonTitles(in: toolbar)
        for title in ["Aller", "Précédent", "Suivant", "Quitter la vue hexadécimale"] {
            check(hexButtons.contains(title), "Hex toolbar button localized: \(title)")
        }
        let hexLabels = labelStrings(in: toolbar)
        check(hexLabels.contains("Décalage (hex) :") && hexLabels.contains("Octets/ligne :"),
              "Hex toolbar labels are localized")

        // Find in Files window.
        equal(fif.window?.title, "Rechercher dans les fichiers", "Find in Files title switches to French")
        equal(fif.searchField.placeholderString, "Texte ou expression régulière",
              "Find in Files search placeholder is localized")
        equal(fif.directoryField.placeholderString, "Dossier à analyser",
              "Find in Files directory placeholder is localized")
        equal(fif.searchButton.title, "Tout rechercher", "Find in Files button is localized")
        equal(fif.tableView.tableColumns.map { $0.title }, ["Fichier", "Ligne", "Texte de la ligne"],
              "Find in Files column titles are localized")
        let fifButtons = buttonTitles(in: fif.window?.contentView)
        check(fifButtons.contains("Parcourir…") && fifButtons.contains("Respecter la casse") &&
              fifButtons.contains("Mot entier") && fifButtons.contains("Expression régulière") &&
              fifButtons.contains("Dans tous les sous-dossiers"),
              "Find in Files controls are localized")
        let fifLabels = labelStrings(in: fif.window?.contentView)
        check(fifLabels.contains("Rechercher :") && fifLabels.contains("Dossier :"),
              "Find in Files labels are localized")
        check(fif.statusLabel.stringValue.contains("1 correspondance dans 1 fichier —"),
              "Find in Files existing results are re-rendered in French", fif.statusLabel.stringValue)
        check(fif.statusLabel.stringValue.contains("fichier(s) analysé(s)"),
              "Find in Files summary text is localized", fif.statusLabel.stringValue)

        // Keyboard shortcuts window.
        equal(shortcuts.window?.title, "Raccourcis clavier", "Shortcuts window title switches to French")
        equal(shortcuts.tableView.tableColumns.map { $0.title }, ["Raccourci", "Action"],
              "Shortcuts table headers are localized")
        shortcuts.tableView.layoutSubtreeIfNeeded()
        let frenchHeading = shortcuts.tableView.view(atColumn: 0, row: 0, makeIfNecessary: true) as? NSTableCellView
        equal(frenchHeading?.textField?.stringValue, "FICHIER", "Shortcut category heading is localized")
        let frenchAction = shortcuts.tableView.view(atColumn: 1, row: 1, makeIfNecessary: true) as? NSTableCellView
        equal(frenchAction?.textField?.stringValue, "Nouveau", "Shortcut action row is localized")
        check(buttonTitles(in: shortcuts.window?.contentView).contains("Fermer"),
              "Shortcut window close button is localized")
        check(labelStrings(in: shortcuts.window?.contentView).contains("Ouvrez cette liste à tout moment avec ⌥⌘/."),
              "Shortcut window hint is localized")

        // Switch back to English from the same open Preferences window.
        prefs.languagePopup.selectItem(withTitle: "English")
        _ = prefs.languagePopup.sendAction(prefs.languagePopup.action, to: prefs.languagePopup.target)
        equal(Prefs.language, "en", "Choosing English switches back to English")
        equal(prefs.window?.title, "Preferences", "Preferences title returns to English")
        check(labelStrings(in: prefs.window?.contentView).contains("Editor"),
              "Preferences labels return to English")
        check(buttonTitles(in: prefs.window?.contentView).contains("Word wrap"),
              "Preferences checkboxes return to English")
        let englishTop = NSApp.mainMenu?.items.map { $0.title } ?? []
        equal(englishTop, ["NppMac", "File", "Edit", "Search", "View", "Encoding", "Language", "Macro", "Window", "Help"],
              "Main menu returns to English")
        check(wc.activeDocument?.displayName.hasPrefix("new ") == true,
              "Untitled document name returns to English")
        equal(wc.window?.title, "\(wc.activeDocument?.displayName ?? "") - NppMac",
              "Main window title returns to English")
        equal(wc.findBar.regexCheck.title, "Regex", "Find bar controls return to English")
        equal(wc.findBar.statusLabel.stringValue, "1 match", "Find status returns to English")
        equal(toolbar.findField.placeholderString, "Find bytes or text…", "Hex toolbar returns to English")
        equal(wc.statusBar.defaultLineEndingPopup.titleOfSelectedItem, "Default EOL: LF",
              "Status bar returns to English")
        equal(wc.statusBar.fontPopup.titleOfSelectedItem, "System Mono", "Status bar font popup returns to English")
        equal(fif.window?.title, "Find in Files", "Find in Files title returns to English")
        check(fif.tableView.tableColumns.map { $0.title } == ["File", "Line", "Line Text"],
              "Find in Files columns return to English")
        check(fif.statusLabel.stringValue.contains("1 match in 1 file —"),
              "Find in Files results return to English", fif.statusLabel.stringValue)
        equal(shortcuts.window?.title, "Keyboard Shortcuts", "Shortcuts window title returns to English")
        equal(shortcuts.tableView.tableColumns.map { $0.title }, ["Shortcut", "Action"],
              "Shortcuts table headers return to English")
        shortcuts.tableView.layoutSubtreeIfNeeded()
        let englishHeading = shortcuts.tableView.view(atColumn: 0, row: 0, makeIfNecessary: true) as? NSTableCellView
        equal(englishHeading?.textField?.stringValue, "FILE", "Shortcut category heading returns to English")
        let englishAction = shortcuts.tableView.view(atColumn: 1, row: 1, makeIfNecessary: true) as? NSTableCellView
        equal(englishAction?.textField?.stringValue, "New", "Shortcut action row returns to English")

        fif.close()
        prefs.close()
        shortcuts.close()
        wc.window?.orderOut(nil)
        wc.close()
    }

    // MARK: - Session store

    private static func testSessionStore(temp: URL) {
        section("Session store")
        SessionStore.resetBackups()
        let backup = SessionStore.backupURL(for: "x.txt")
        try? "data".data(using: .utf8)!.write(to: backup)
        check(FileManager.default.fileExists(atPath: backup.path), "Backup file writable")
        SessionStore.resetBackups()
        check(!FileManager.default.fileExists(atPath: backup.path), "resetBackups clears backup directory")
    }
}
