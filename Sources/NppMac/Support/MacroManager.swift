import AppKit

struct MacroStep: Codable {
    var location: Int
    var removedLength: Int
    var inserted: String
}

final class MacroRecorder {
    let document: Document
    var steps: [MacroStep] = []

    init(document: Document) {
        self.document = document
    }

    func record(range: NSRange, changeInLength delta: Int, newText: String) {
        let removed = max(0, range.length - delta)
        if removed == 0 {
            // Pure insertion: coalesce with a contiguous previous insertion.
            if let last = steps.last, last.removedLength == 0,
               range.location == last.location + (last.inserted as NSString).length {
                steps[steps.count - 1].inserted += newText
                return
            }
        } else if newText.isEmpty {
            // Pure deletion: coalesce backspaces and forward deletes.
            if let last = steps.last, last.inserted.isEmpty {
                if range.location + removed == last.location {
                    steps[steps.count - 1] = MacroStep(location: range.location,
                                                       removedLength: last.removedLength + removed,
                                                       inserted: "")
                    return
                }
                if range.location == last.location {
                    steps[steps.count - 1].removedLength += removed
                    return
                }
            }
        }
        steps.append(MacroStep(location: range.location, removedLength: removed, inserted: newText))
    }

    /// Replays the recorded edits on the given editor (undoable as one group).
    func play(on editor: EditorViewController) {
        guard !steps.isEmpty else { return }
        let textView = editor.textView!
        let tm = editor.document.undoManager
        tm.beginUndoGrouping()
        tm.setActionName(L10n.t("Play Macro"))
        for step in steps {
            let currentLength = textView.textLength
            let location = clamp(step.location, 0, currentLength)
            let length = clamp(step.removedLength, 0, currentLength - location)
            let range = NSRange(location: location, length: length)
            if textView.shouldChangeText(in: range, replacementString: step.inserted) {
                textView.textStorage?.replaceCharacters(in: range, with: step.inserted)
                textView.didChangeText()
            }
            let newCaret = location + (step.inserted as NSString).length
            textView.setSelectedRange(NSRange(location: clamp(newCaret, 0, textView.textLength), length: 0))
        }
        tm.endUndoGrouping()
    }
}

final class MacroManager {
    static let shared = MacroManager()

    private(set) var activeRecorder: MacroRecorder?

    var isRecording: Bool { activeRecorder != nil }

    func startRecording(for document: Document) {
        activeRecorder = MacroRecorder(document: document)
    }

    @discardableResult
    func stopRecording() -> MacroRecorder? {
        let recorder = activeRecorder
        activeRecorder = nil
        return recorder
    }

    func recordEdit(textStorage: NSTextStorage, range: NSRange, changeInLength delta: Int, document: Document) {
        guard let recorder = activeRecorder, recorder.document === document else { return }
        guard range.upperBound <= textStorage.length else { return }
        let newText = (textStorage.string as NSString).substring(with: range)
        recorder.record(range: range, changeInLength: delta, newText: newText)
    }

    // MARK: - Persistence

    var macrosDirectory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return base.appendingPathComponent("NppMac/macros", isDirectory: true)
    }

    func savedMacros() -> [URL] {
        let fm = FileManager.default
        guard let items = try? fm.contentsOfDirectory(at: macrosDirectory, includingPropertiesForKeys: nil) else {
            return []
        }
        return items.filter { $0.pathExtension.lowercased() == "json" }
            .sorted { $0.lastPathComponent.localizedCaseInsensitiveCompare($1.lastPathComponent) == .orderedAscending }
    }

    func save(_ recorder: MacroRecorder, name: String) throws -> URL {
        try FileManager.default.createDirectory(at: macrosDirectory, withIntermediateDirectories: true)
        let safeName = name.replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let fileURL = macrosDirectory.appendingPathComponent(safeName + ".json")
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(recorder.steps)
        try data.write(to: fileURL, options: .atomic)
        return fileURL
    }

    func loadSteps(from url: URL) throws -> [MacroStep] {
        let data = try Data(contentsOf: url)
        return try JSONDecoder().decode([MacroStep].self, from: data)
    }
}
