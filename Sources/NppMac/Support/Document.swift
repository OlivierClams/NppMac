import AppKit

enum DocumentError: LocalizedError {
    case noURL
    case encodingFailed(String)

    var errorDescription: String? {
        switch self {
        case .noURL: return L10n.t("The document has no file location.")
        case .encodingFailed(let name): return L10n.f("The text cannot be encoded as %@.", name)
        }
    }
}

final class Document {
    var url: URL?
    var text: String = ""
    var encoding: TextEncoding = .utf8
    var lineEnding: LineEnding = .lf
    var language: Language = .plainText
    var isDirty: Bool = false
    var isHexMode: Bool = false
    var hexData: Data?
    var originalData: Data?
    var hexDataValid: Bool = false
    var bookmarks: Set<Int> = []
    var cursorLocation: Int = 0
    var cursorLength: Int = 0
    var scrollOrigin: NSPoint = .zero
    let undoManager = UndoManager()

    private var untitledNumber: Int?
    private static var untitledCounter = 0

    init() {
        Document.untitledCounter += 1
        untitledNumber = Document.untitledCounter
        encoding = TextEncoding.named(Prefs.defaultEncodingName) ?? .utf8
        lineEnding = Prefs.defaultLineEnding
    }

    convenience init(contents: String, language: Language = .plainText) {
        self.init()
        text = contents.normalizingLineEndings()
        self.language = language
        isDirty = false
    }

    static func load(url: URL) throws -> Document {
        let data = try Data(contentsOf: url)
        let doc = Document()
        doc.untitledNumber = nil
        doc.url = url
        doc.applyLoadedData(data)
        doc.language = Language.detect(fileName: url.lastPathComponent)
        doc.isDirty = false
        return doc
    }

    var displayName: String {
        if let url { return url.lastPathComponent }
        if let untitledNumber { return L10n.f("new %d", untitledNumber) }
        return L10n.t("new")
    }

    var fileSize: Int {
        if isHexMode, let hexData { return hexData.count }
        if let originalData, !isDirty { return originalData.count }
        if let encoded = try? encodedData() { return encoded.count }
        return originalData?.count ?? 0
    }

    var isUntitled: Bool { url == nil }

    // MARK: - Loading

    private func applyLoadedData(_ data: Data) {
        let result = EncodingSupport.decode(data)
        let normalized = result.text.normalizingLineEndings()
        lineEnding = LineEnding.detect(in: result.text)
        text = normalized
        encoding = result.encoding
        originalData = data
        hexDataValid = false
        hexData = nil
        bookmarks = []
    }

    func reload() throws {
        guard let url else { throw DocumentError.noURL }
        let data = try Data(contentsOf: url)
        applyLoadedData(data)
        isDirty = false
    }

    func reload(with newEncoding: TextEncoding) throws {
        guard let url else { throw DocumentError.noURL }
        let data = try Data(contentsOf: url)
        var body = data
        if !newEncoding.bom.isEmpty, body.starts(with: newEncoding.bom) {
            body = body.dropFirst(newEncoding.bom.count)
        }
        guard let decoded = String(data: body, encoding: newEncoding.encoding) else {
            throw DocumentError.encodingFailed(newEncoding.name)
        }
        lineEnding = LineEnding.detect(in: decoded)
        text = decoded.normalizingLineEndings()
        encoding = newEncoding
        originalData = data
        hexDataValid = false
        isDirty = false
    }

    // MARK: - Saving

    func encodedData() throws -> Data {
        guard let data = EncodingSupport.encode(text, as: encoding, lineEnding: lineEnding) else {
            throw DocumentError.encodingFailed(encoding.name)
        }
        return data
    }

    /// Writes the document. If `target` is nil the current URL is used.
    func save(to target: URL? = nil) throws {
        guard let destination = target ?? url else { throw DocumentError.noURL }
        let data: Data
        if isHexMode, let hexData {
            data = hexData
        } else {
            data = try encodedData()
        }
        try data.write(to: destination, options: .atomic)
        if target != nil || url == nil {
            url = destination
            untitledNumber = nil
            if !isHexMode {
                language = Language.detect(fileName: destination.lastPathComponent)
            }
        }
        originalData = data
        if isHexMode { hexData = data }
        isDirty = false
        Prefs.addRecentFile(destination)
    }

    // MARK: - Hex mode

    func enterHexMode() {
        if !hexDataValid || hexData == nil {
            if let url, !isDirty, let disk = try? Data(contentsOf: url) {
                hexData = disk
                originalData = disk
            } else {
                hexData = (try? encodedData()) ?? Data()
                if originalData == nil { originalData = hexData }
            }
            hexDataValid = true
        }
        isHexMode = true
    }

    func leaveHexMode() {
        isHexMode = false
    }

    /// Called after the hex editor modified the raw bytes.
    func hexDataDidChange(_ data: Data) {
        hexData = data
        hexDataValid = true
        // Refresh the text representation using the current encoding when possible.
        if let decoded = EncodingSupport.decode(data, as: encoding) {
            text = decoded.normalizingLineEndings()
        } else {
            let result = EncodingSupport.decode(data)
            text = result.text.normalizingLineEndings()
            encoding = result.encoding
        }
        isDirty = (data != originalData)
    }

    /// Called after the text view modified the text.
    func noteTextEdited(_ newText: String) {
        text = newText
        hexDataValid = false
        isDirty = true
    }
}
