import Foundation

/// Native source-code formatter used by Edit > Format Source Code (⌃⇧F).
/// Mirrors the role of Code::Blocks' "Source Code Formatter" (AStyle):
/// re-indents the selected block (or whole file), normalizes spacing and
/// places braces. C-family languages use Allman (ANSI) braces, the
/// Code::Blocks default; brace-sensitive languages such as Swift or Go use
/// attached braces.
enum SourceFormatter {

    struct Context {
        /// One entry per open brace; `true` when that brace opens a `switch`.
        var braceStack: [Bool] = []
        var depth: Int { braceStack.count }
    }

    private enum BraceStyle {
        case allman
        case attached
    }

    private enum TokenKind {
        case word, number, string, lineComment, blockComment, preprocessor, punctuation, newline
    }

    private struct Token {
        let kind: TokenKind
        let text: String
        let spaceBefore: Bool
    }

    private static let allmanLanguages: Set<Language> = [.c, .cpp, .objectiveC, .java, .csharp]
    private static let attachedLanguages: Set<Language> = [
        .swift, .javascript, .typescript, .kotlin, .scala, .groovy,
        .dart, .go, .rust, .zig, .protobuf
    ]
    private static let preprocessorLanguages: Set<Language> = [.c, .cpp, .objectiveC, .csharp]

    static func isSupported(_ language: Language) -> Bool {
        allmanLanguages.contains(language) || attachedLanguages.contains(language)
    }

    private static func style(for language: Language) -> BraceStyle {
        allmanLanguages.contains(language) ? .allman : .attached
    }

    private static let controlKeywords: Set<String> = [
        "if", "for", "while", "switch", "catch", "synchronized", "with", "guard",
        "when", "return", "throw", "new", "delete", "in", "of", "else", "do",
        "try", "using", "lock", "fixed", "foreach", "func"
    ]
    private static let prefixKeywords: Set<String> = controlKeywords.union([
        "case", "default", "where", "is", "as", "not", "and", "or", "await",
        "yield", "typeof", "sizeof", "void", "assert", "unless", "until", "repeat"
    ])

    private static let ambiguousSpacing: Set<String> = [
        "<", ">", "<<", ">>", "*", "&", "|", "?", ":", "...", "..", "..<", "->", "'"
    ]
    private static let openingTokens: Set<String> = ["(", "[", "{", ".", "?.", "::", "@", "#", "'"]
    private static let closingNoSpaceBefore: Set<String> = [
        ")", "]", ";", ",", ".", "?.", "::", "..<", "..", "..."
    ]
    private static let operators: [String] = [
        ">>>=", "<<=", ">>=", ">>>", "===", "!==", "<=>", "??=", "..<", "...",
        "?.", "??", "=>", "->", "::", "++", "--", "==", "!=", "<=", ">=",
        "&&", "||", "+=", "-=", "*=", "/=", "%=", "&=", "|=", "^=", "<<",
        ">>", ":=", "<-", ".."
    ]

    // MARK: - Public formatting

    static func contextBefore(_ prefix: String, language: Language) -> Context {
        var context = Context()
        guard isSupported(language) else { return context }
        let tokens = tokenize(prefix, language: language)
        var pendingSwitch = false
        for token in tokens {
            if token.kind == .word && token.text == "switch" {
                pendingSwitch = true
            } else if token.kind == .punctuation && token.text == "{" {
                context.braceStack.append(pendingSwitch)
                pendingSwitch = false
            } else if token.kind == .punctuation && token.text == "}" {
                if !context.braceStack.isEmpty { context.braceStack.removeLast() }
                pendingSwitch = false
            } else if token.kind == .punctuation && token.text == ";" {
                pendingSwitch = false
            }
        }
        return context
    }

    static func format(_ source: String, language: Language, indentUnit: String,
                       initialContext: Context = Context()) -> String {
        guard isSupported(language), !source.isEmpty else { return source }
        let tokens = tokenize(source, language: language)
        var emitter = Emitter(style: style(for: language), indentUnit: indentUnit,
                              initialStack: initialContext.braceStack)
        emitter.run(tokens)
        return emitter.finish(hadTrailingNewline: source.hasSuffix("\n"))
    }

    // MARK: - Tokenizer

    private static func tokenize(_ source: String, language: Language) -> [Token] {
        let chars = Array(source)
        let n = chars.count
        var i = 0
        var tokens: [Token] = []
        var atLineStart = true
        var pendingSpace = false

        func peek(_ offset: Int) -> Character? {
            let idx = i + offset
            return idx < n ? chars[idx] : nil
        }
        func emit(_ kind: TokenKind, _ text: String) {
            tokens.append(Token(kind: kind, text: text, spaceBefore: pendingSpace))
            pendingSpace = false
            atLineStart = false
        }

        while i < n {
            let c = chars[i]
            if c == "\n" {
                tokens.append(Token(kind: .newline, text: "\n", spaceBefore: false))
                i += 1
                atLineStart = true
                pendingSpace = false
                continue
            }
            if c == " " || c == "\t" || c == "\r" {
                pendingSpace = true
                i += 1
                continue
            }
            if atLineStart && c == "#" && preprocessorLanguages.contains(language) {
                var j = i
                var text = ""
                while j < n {
                    if chars[j] == "\n" { break }
                    if chars[j] == "\\" && j + 1 < n && chars[j + 1] == "\n" {
                        text.append("\\\n")
                        j += 2
                        continue
                    }
                    text.append(chars[j])
                    j += 1
                }
                emit(.preprocessor, text.trimmingCharacters(in: .whitespaces))
                i = j
                continue
            }

            if c == "/" && peek(1) == "/" {
                var j = i + 2
                while j < n && chars[j] != "\n" { j += 1 }
                emit(.lineComment, String(chars[i..<j]).trimmingCharacters(in: .whitespaces))
                i = j
                continue
            }
            if c == "/" && peek(1) == "*" {
                var j = i + 2
                while j < n {
                    if chars[j] == "*" && j + 1 < n && chars[j + 1] == "/" {
                        j += 2
                        break
                    }
                    j += 1
                }
                emit(.blockComment, String(chars[i..<j]))
                i = j
                continue
            }

            if let raw = tryReadRawString(chars, at: i, language: language) {
                emit(.string, raw.text)
                i = raw.end
                continue
            }

            if c == "\"" {
                let start = i
                var j = i + 1
                if j + 1 < n && chars[j] == "\"" && chars[j + 1] == "\"" {
                    j += 2
                    while j < n {
                        if chars[j] == "\"" && j + 2 < n && chars[j + 1] == "\"" && chars[j + 2] == "\"" {
                            j += 3
                            break
                        }
                        j += 1
                    }
                } else {
                    while j < n {
                        let ch = chars[j]
                        if ch == "\\" {
                            if j + 1 < n && chars[j + 1] == "\n" { j += 2; continue }
                            j += 2
                            continue
                        }
                        if ch == "\"" { j += 1; break }
                        if ch == "\n" { break }
                        j += 1
                    }
                }
                emit(.string, String(chars[start..<j]))
                i = j
                continue
            }

            if c == "`" {
                let start = i
                var j = i + 1
                while j < n {
                    if chars[j] == "\\" && j + 1 < n { j += 2; continue }
                    if chars[j] == "`" { j += 1; break }
                    j += 1
                }
                emit(.string, String(chars[start..<j]))
                i = j
                continue
            }

            if c == "'" {
                if let end = charLiteralEnd(chars, at: i) {
                    emit(.string, String(chars[i..<end]))
                    i = end
                    continue
                }
            }

            if c == "/" && (language == .javascript || language == .typescript)
                && canStartRegex(tokens) {
                if let end = regexEnd(chars, at: i) {
                    emit(.string, String(chars[i..<end]))
                    i = end
                    continue
                }
            }

            if c.isLetter || c == "_" || c == "$" {
                let start = i
                var j = i + 1
                while j < n && (chars[j].isLetter || chars[j].isNumber || chars[j] == "_" || chars[j] == "$") {
                    j += 1
                }
                emit(.word, String(chars[start..<j]))
                i = j
                continue
            }

            if c.isNumber {
                let start = i
                var j = i + 1
                while j < n {
                    let ch = chars[j]
                    if ch.isLetter || ch.isNumber || ch == "_" {
                        j += 1
                    } else if ch == "'" && j + 1 < n && (chars[j + 1].isNumber || chars[j + 1].isLetter) {
                        j += 1
                    } else if ch == "." && j + 1 < n && chars[j + 1].isNumber {
                        j += 1
                    } else if (ch == "+" || ch == "-") && (chars[j - 1] == "e" || chars[j - 1] == "E") {
                        j += 1
                    } else {
                        break
                    }
                }
                emit(.number, String(chars[start..<j]))
                i = j
                continue
            }

            var matched: String?
            for op in operators where op.count <= n - i {
                var ok = true
                var k = 0
                for ch in op {
                    if chars[i + k] != ch { ok = false; break }
                    k += 1
                }
                if ok { matched = op; break }
            }
            if let op = matched {
                emit(.punctuation, op)
                i += op.count
            } else {
                emit(.punctuation, String(c))
                i += 1
            }
        }
        return tokens
    }

    private static func charLiteralEnd(_ chars: [Character], at start: Int) -> Int? {
        let n = chars.count
        guard start + 1 < n else { return nil }
        var j = start + 1
        if chars[j] == "\\" { j += 1 }
        let limit = min(n, start + 12)
        while j < limit {
            if chars[j] == "'" && j > start + 1 { return j + 1 }
            if chars[j] == "\n" { return nil }
            j += 1
        }
        return nil
    }

    private static func canStartRegex(_ tokens: [Token]) -> Bool {
        guard let last = tokens.last(where: { $0.kind != .newline }) else { return true }
        if last.kind == .word { return prefixKeywords.contains(last.text) }
        if last.kind == .punctuation {
            return !(last.text == ")" || last.text == "]" || last.text == "}" ||
                     last.text == "++" || last.text == "--")
        }
        return false
    }

    private static func regexEnd(_ chars: [Character], at start: Int) -> Int? {
        let n = chars.count
        var j = start + 1
        var inClass = false
        while j < n {
            let ch = chars[j]
            if ch == "\n" { return nil }
            if ch == "\\" { j += 2; continue }
            if ch == "[" { inClass = true }
            else if ch == "]" { inClass = false }
            else if ch == "/" && !inClass {
                j += 1
                while j < n && chars[j].isLetter { j += 1 }
                return j
            }
            j += 1
        }
        return nil
    }

    private static func matches(_ chars: [Character], _ index: Int, _ target: [Character]) -> Bool {
        guard index + target.count <= chars.count else { return false }
        for k in 0..<target.count where chars[index + k] != target[k] { return false }
        return true
    }

    private static func tryReadRawString(_ chars: [Character], at start: Int, language: Language) -> (text: String, end: Int)? {
        let n = chars.count
        let c = chars[start]

        // Swift raw strings: #"..."# and #"""..."""#
        if c == "#" {
            var h = 0
            while start + h < n && chars[start + h] == "#" { h += 1 }
            guard start + h < n && chars[start + h] == "\"" else { return nil }
            let triple = start + h + 2 < n && chars[start + h + 1] == "\"" && chars[start + h + 2] == "\""
            let quote = triple ? "\"\"\"" : "\""
            let opening = String(repeating: "#", count: h) + quote
            let closing = quote + String(repeating: "#", count: h)
            let closeChars = Array(closing)
            var j = start + opening.count
            while j < n {
                if matches(chars, j, closeChars) {
                    let end = j + closeChars.count
                    return (String(chars[start..<end]), end)
                }
                j += 1
            }
            return (String(chars[start..<n]), n)
        }

        // Rust raw strings: r"..." / r#"..."# / br#"..."# / rb#"..."#
        if language == .rust {
            var p = start
            if chars[p] == "r" {
                p += 1
            } else if (chars[p] == "b" || chars[p] == "c") && p + 1 < n && chars[p + 1] == "r" {
                p += 2
            } else {
                p = -1
            }
            if p >= 0 {
                var h = 0
                while p + h < n && chars[p + h] == "#" { h += 1 }
                if p + h < n && chars[p + h] == "\"" {
                    let closing = "\"" + String(repeating: "#", count: h)
                    let closeChars = Array(closing)
                    var j = p + h + 1
                    while j < n {
                        if matches(chars, j, closeChars) {
                            let end = j + closeChars.count
                            return (String(chars[start..<end]), end)
                        }
                        j += 1
                    }
                    return (String(chars[start..<n]), n)
                }
            }
        }

        // C++ raw strings: R"delim(...)delim"
        if language == .cpp && c == "R" && start + 1 < n && chars[start + 1] == "\"" {
            var j = start + 2
            var delim = ""
            while j < n && chars[j] != "(" && chars[j] != "\n" && delim.count <= 16 {
                delim.append(chars[j])
                j += 1
            }
            if j < n && chars[j] == "(" {
                let close = Array(")" + delim + "\"")
                j += 1
                while j < n {
                    if matches(chars, j, close) {
                        let end = j + close.count
                        return (String(chars[start..<end]), end)
                    }
                    j += 1
                }
                return (String(chars[start..<n]), n)
            }
        }

        // C# verbatim and interpolated strings.
        if language == .csharp {
            if c == "@" && start + 1 < n && chars[start + 1] == "\"" {
                var j = start + 2
                while j < n {
                    if chars[j] == "\"" {
                        if j + 1 < n && chars[j + 1] == "\"" { j += 2; continue }
                        j += 1
                        break
                    }
                    j += 1
                }
                return (String(chars[start..<j]), j)
            }
            if c == "$" && start + 1 < n && chars[start + 1] == "\"" {
                let startQuote = start + 1
                var j = startQuote + 1
                while j < n {
                    if chars[j] == "\\" && j + 1 < n { j += 2; continue }
                    if chars[j] == "\"" { j += 1; break }
                    if chars[j] == "\n" { break }
                    j += 1
                }
                return (String(chars[start..<j]), j)
            }
        }
        return nil
    }

    // MARK: - Emitter

    private struct Emitter {
        let style: BraceStyle
        let indentUnit: String
        var output: [String] = []
        var current = ""
        var lineIndent = 0
        var depth: Int
        var braceStack: [Bool]
        var pendingBreak = false
        var pendingBlank = false
        var sourceLineHadToken = false
        var parenDepth = 0
        var lastToken: Token?
        var lastUnary = false
        var afterCloseBrace = false
        var afterCloseBraceNewline = false
        var pendingSwitchBrace = false
        var caseLabel = false
        var caseLabelParen = 0

        init(style: BraceStyle, indentUnit: String, initialStack: [Bool]) {
            self.style = style
            self.indentUnit = indentUnit
            self.braceStack = initialStack
            self.depth = initialStack.count
        }

        mutating func run(_ tokens: [Token]) {
            var index = 0
            while index < tokens.count {
                let token = tokens[index]
                switch token.kind {
                case .newline:
                    handleNewline()
                    index += 1
                    continue
                case .preprocessor:
                    emitPreprocessor(token)
                    index += 1
                    continue
                case .blockComment where token.text.contains("\n"):
                    emitMultilineBlockComment(token)
                    index += 1
                    continue
                default:
                    break
                }
                if token.kind == .punctuation && token.text == "}" {
                    handleCloseBrace(token)
                    index += 1
                    continue
                }
                if token.kind == .punctuation && token.text == "{" {
                    handleOpenBrace(token)
                    index += 1
                    continue
                }
                if token.kind == .word && isCaseLabelStart(tokens, at: index) {
                    handleCaseLabelStart(token)
                    index += 1
                    continue
                }
                emitGeneric(token)
                index += 1
            }
        }

        mutating func finish(hadTrailingNewline: Bool) -> String {
            flushLine()
            while let last = output.last, last.isEmpty { output.removeLast() }
            guard !output.isEmpty else { return "" }
            var result = output.joined(separator: "\n")
            if hadTrailingNewline { result += "\n" }
            return result
        }

        private func isCaseLabelStart(_ tokens: [Token], at index: Int) -> Bool {
            guard let top = braceStack.last, top else { return false }
            let token = tokens[index]
            guard token.kind == .word else { return false }
            if token.text == "case" { return true }
            if token.text == "default" {
                var j = index + 1
                while j < tokens.count && tokens[j].kind == .newline { j += 1 }
                return j < tokens.count && tokens[j].kind == .punctuation && tokens[j].text == ":"
            }
            return false
        }

        // MARK: Line management

        private mutating func applyPendingBlank() {
            if pendingBlank {
                if let last = output.last, !last.isEmpty { output.append("") }
                pendingBlank = false
            }
        }

        private mutating func flushLine() {
            var line = current
            while let last = line.last, last == " " || last == "\t" { line.removeLast() }
            if !line.isEmpty {
                output.append(String(repeating: indentUnit, count: max(0, lineIndent)) + line)
            }
            current = ""
            lastToken = nil
            lastUnary = false
        }

        private mutating func handleNewline() {
            if sourceLineHadToken {
                sourceLineHadToken = false
                if current.isEmpty {
                    pendingBreak = true
                } else if afterCloseBrace {
                    afterCloseBraceNewline = true
                } else {
                    pendingBreak = true
                }
            } else if !output.isEmpty || !current.isEmpty {
                pendingBlank = true
            }
        }

        // MARK: Token handlers

        private mutating func emitPreprocessor(_ token: Token) {
            flushLine()
            pendingBreak = false
            afterCloseBrace = false
            applyPendingBlank()
            let parts = token.text.components(separatedBy: "\n")
            for (partIndex, part) in parts.enumerated() {
                var line = part
                if partIndex == 0 {
                    line = line.trimmingCharacters(in: .whitespaces)
                }
                while let last = line.last, last == " " || last == "\t" { line.removeLast() }
                output.append(line)
            }
            pendingBreak = true
            sourceLineHadToken = true
            lastToken = nil
            lastUnary = false
        }

        private mutating func emitMultilineBlockComment(_ token: Token) {
            if afterCloseBrace {
                if pendingBlank {
                    afterCloseBrace = false
                    pendingBreak = true
                } else if canAttachToCloseBrace(token) {
                    afterCloseBrace = false
                    pendingBreak = false
                } else {
                    afterCloseBrace = false
                    pendingBreak = true
                }
            }
            if pendingBreak {
                flushLine()
                pendingBreak = false
            }
            let parts = token.text.components(separatedBy: "\n")
            if current.isEmpty {
                applyPendingBlank()
                lineIndent = depth
            } else if !current.hasSuffix(" ") {
                current += " "
            }
            current += parts[0].trimmingCharacters(in: .whitespaces)
            for part in parts.dropFirst() {
                flushLine()
                let trimmed = part.trimmingCharacters(in: .whitespaces)
                lineIndent = depth
                if trimmed.isEmpty {
                    current = ""
                } else if trimmed.hasPrefix("*") {
                    current = " " + trimmed
                } else {
                    current = trimmed
                }
            }
            lastToken = token
            lastUnary = false
            sourceLineHadToken = true
            pendingBreak = true
        }

        private mutating func handleCaseLabelStart(_ token: Token) {
            afterCloseBrace = false
            pendingBreak = true
            flushLine()
            pendingBreak = false
            if current.isEmpty {
                applyPendingBlank()
                lineIndent = max(0, depth - 1)
            }
            current = token.text
            lastToken = token
            lastUnary = false
            sourceLineHadToken = true
            caseLabel = true
            caseLabelParen = parenDepth
        }

        private mutating func handleOpenBrace(_ token: Token) {
            if afterCloseBrace {
                afterCloseBrace = false
                pendingBreak = true
            }
            let isSwitch = pendingSwitchBrace
            pendingSwitchBrace = false
            switch style {
            case .allman:
                pendingBreak = true
                flushLine()
                pendingBreak = false
                if current.isEmpty {
                    applyPendingBlank()
                    lineIndent = depth
                }
                current += "{"
            case .attached:
                if pendingBreak {
                    flushLine()
                    pendingBreak = false
                }
                if current.isEmpty {
                    applyPendingBlank()
                    lineIndent = depth
                } else if !current.hasSuffix(" ") {
                    current += " "
                }
                current += "{"
            }
            braceStack.append(isSwitch)
            depth += 1
            pendingBreak = true
            lastToken = token
            lastUnary = false
            sourceLineHadToken = true
        }

        private mutating func handleCloseBrace(_ token: Token) {
            afterCloseBrace = false
            pendingBreak = true
            flushLine()
            pendingBreak = false
            if !braceStack.isEmpty { braceStack.removeLast() }
            depth = max(0, depth - 1)
            applyPendingBlank()
            lineIndent = depth
            current = "}"
            lastToken = token
            lastUnary = false
            sourceLineHadToken = true
            afterCloseBrace = true
            afterCloseBraceNewline = false
        }

        private func canAttachToCloseBrace(_ token: Token) -> Bool {
            if token.kind == .lineComment || token.kind == .blockComment {
                return !afterCloseBraceNewline
            }
            guard token.kind == .punctuation || token.kind == .word else { return false }
            if token.kind == .punctuation {
                return [";", ",", ")", "]", ".", "?.", "::", "->"].contains(token.text)
            }
            if token.text == "while" { return true }
            if style == .attached && ["else", "catch", "finally"].contains(token.text) { return true }
            return false
        }

        private mutating func emitGeneric(_ token: Token) {
            if afterCloseBrace {
                if pendingBlank {
                    afterCloseBrace = false
                    pendingBreak = true
                } else if canAttachToCloseBrace(token) {
                    afterCloseBrace = false
                    pendingBreak = false
                } else {
                    afterCloseBrace = false
                    pendingBreak = true
                }
            }
            if pendingBreak {
                flushLine()
                pendingBreak = false
            }
            if current.isEmpty {
                applyPendingBlank()
                lineIndent = depth
            }
            let previous = lastToken
            let prefixUnary = isPrefixUnary(token, previous: previous)
            if !current.isEmpty {
                var needsSpace = spaceBefore(previous: previous, previousUnary: lastUnary,
                                             current: token, currentPrefixUnary: prefixUnary)
                if token.kind == .lineComment || token.kind == .blockComment { needsSpace = true }
                if needsSpace && !current.hasSuffix(" ") { current += " " }
            }
            current += token.text
            lastToken = token
            lastUnary = prefixUnary
            sourceLineHadToken = true

            if token.kind == .word {
                if token.text == "switch" { pendingSwitchBrace = true }
            } else if token.kind == .punctuation {
                switch token.text {
                case "(":
                    parenDepth += 1
                case ")":
                    parenDepth = max(0, parenDepth - 1)
                case ";":
                    if parenDepth == 0 { pendingBreak = true }
                    pendingSwitchBrace = false
                case ":":
                    if caseLabel && parenDepth == caseLabelParen {
                        caseLabel = false
                        pendingBreak = true
                    }
                default:
                    break
                }
            }
            if token.kind == .lineComment {
                pendingBreak = true
            }
        }

        // MARK: Spacing

        private func isPrefixUnary(_ token: Token, previous: Token?) -> Bool {
            guard token.kind == .punctuation else { return false }
            let t = token.text
            if t == "~" { return true }
            if t == "!" {
                guard let prev = previous else { return true }
                if prev.kind == .word { return SourceFormatter.prefixKeywords.contains(prev.text) }
                if prev.kind == .number || prev.kind == .string { return false }
                if prev.kind == .punctuation && [")", "]", "++", "--"].contains(prev.text) { return false }
                return true
            }
            if t == "+" || t == "-" {
                guard let prev = previous else { return true }
                if prev.kind == .word { return SourceFormatter.prefixKeywords.contains(prev.text) }
                if prev.kind == .number || prev.kind == .string { return false }
                if prev.kind == .punctuation && [")", "]", "++", "--"].contains(prev.text) { return false }
                return true
            }
            if t == "++" || t == "--" {
                guard let prev = previous else { return true }
                if prev.kind == .word || prev.kind == .number || prev.kind == .string { return false }
                if prev.kind == .punctuation && [")", "]", "++", "--"].contains(prev.text) { return false }
                return true
            }
            return false
        }

        private func unarySpaceBefore(previous prev: Token, previousUnary: Bool) -> Bool {
            if previousUnary { return false }
            if prev.kind == .word { return SourceFormatter.prefixKeywords.contains(prev.text) }
            if prev.kind == .punctuation {
                let p = prev.text
                if ["(", "[", "{", ".", "?.", "::", "@", "#"].contains(p) { return false }
                if p == "," { return true }
                if p == ";" { return parenDepth > 0 }
                return true
            }
            return true
        }

        private func spaceBefore(previous: Token?, previousUnary: Bool,
                                 current: Token, currentPrefixUnary: Bool) -> Bool {
            guard let prev = previous else { return false }
            let p = prev.text
            let c = current.text

            if current.kind == .punctuation {
                if [")", "]", ";", ",", ".", "?.", "::"].contains(c) { return false }
                if SourceFormatter.ambiguousSpacing.contains(c) { return current.spaceBefore }
                if c == "(" || c == "[" {
                    if prev.kind == .word { return SourceFormatter.controlKeywords.contains(p) }
                    if prev.kind == .number || prev.kind == .string { return false }
                    if prev.kind == .punctuation {
                        if p == ")" || p == "]" || SourceFormatter.openingTokens.contains(p) { return false }
                        if p == "," { return true }
                        if previousUnary { return false }
                        return true
                    }
                    return false
                }
                if c == "@" || c == "#" {
                    if previousUnary { return false }
                    if prev.kind == .punctuation {
                        if SourceFormatter.openingTokens.contains(p) || p == "," { return p == "," }
                        return true
                    }
                    return true
                }
                if c == "!" || c == "~" || c == "++" || c == "--" ||
                    ((c == "+" || c == "-") && currentPrefixUnary) {
                    if currentPrefixUnary {
                        return unarySpaceBefore(previous: prev, previousUnary: previousUnary)
                    }
                    return false
                }
                if previousUnary { return false }
                return true
            }

            if prev.kind == .punctuation {
                if SourceFormatter.ambiguousSpacing.contains(p) { return current.spaceBefore }
                if p == "(" || p == "[" { return false }
                if p == "," { return true }
                if p == ";" { return parenDepth > 0 }
                if p == "." || p == "?." || p == "::" || p == "@" || p == "#" { return false }
                if p == ")" || p == "]" { return true }
                if previousUnary { return false }
                return true
            }
            return true
        }
    }
}
