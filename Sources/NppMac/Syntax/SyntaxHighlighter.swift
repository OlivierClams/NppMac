import AppKit

struct SyntaxConfig {
    var keywords: Set<String> = []
    var types: Set<String> = []
    var constants: Set<String> = []
    var lineComments: [String] = []
    var blockComments: [(String, String)] = []
    var tripleQuotes = false
    var backtickStrings = false
    var singleQuotes = true
    var caseInsensitive = false
    var preprocessor = false
    var html = false
    var markdown = false
    var jsonKeys = false
    var yamlKeys = false
    var iniKeys = false
    var diff = false
    var css = false
    var tex = false
    var makefile = false
    var dockerfile = false
    var variables = false
    var xquery = false
}

enum SyntaxHighlighter {

    // MARK: - Public entry point

    static func highlight(textStorage: NSTextStorage, language: Language, font: NSFont) {
        let full = NSRange(location: 0, length: textStorage.length)
        let config = config(for: language)
        let paragraph = NSMutableParagraphStyle()
        let spaceWidth = (" " as NSString).size(withAttributes: [.font: font]).width
        paragraph.defaultTabInterval = max(1, spaceWidth * CGFloat(Prefs.tabWidth))
        paragraph.tabStops = []
        paragraph.lineBreakMode = .byWordWrapping
        let base: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: Theme.text,
            .paragraphStyle: paragraph
        ]
        textStorage.beginEditing()
        textStorage.setAttributes(base, range: full)
        guard full.length > 0 else {
            textStorage.endEditing()
            return
        }
        let ns = textStorage.string as NSString

        if config.markdown {
            highlightMarkdown(textStorage, ns: ns, full: full, font: font)
            textStorage.endEditing()
            return
        }
        if config.diff {
            highlightDiff(textStorage, ns: ns, full: full)
            textStorage.endEditing()
            return
        }

        var excluded: [NSRange] = []
        scanCommentsAndStrings(textStorage, ns: ns, config: config, excluded: &excluded)

        let identifiers = identifierRegex
        let identMatches = identifiers.matches(in: ns as String, options: [], range: full)
        for match in identMatches {
            let r = match.range
            if isExcluded(r.location, in: excluded) { continue }
            let word = ns.substring(with: r)
            let key = config.caseInsensitive ? word.lowercased() : word
            if config.keywords.contains(key) {
                textStorage.addAttribute(.foregroundColor, value: Theme.keyword, range: r)
            } else if config.types.contains(key) {
                textStorage.addAttribute(.foregroundColor, value: Theme.type, range: r)
            } else if config.constants.contains(key) {
                textStorage.addAttribute(.foregroundColor, value: Theme.constant, range: r)
            } else if isFunctionCall(after: r.upperBound, in: ns, limit: full.upperBound) {
                textStorage.addAttribute(.foregroundColor, value: Theme.function, range: r)
            }
        }

        if let numberRegex = numberRegex {
            for match in numberRegex.matches(in: ns as String, options: [], range: full) {
                let r = match.range
                if isExcluded(r.location, in: excluded) { continue }
                textStorage.addAttribute(.foregroundColor, value: Theme.number, range: r)
            }
        }

        if config.variables, let varRegex = variableRegex {
            for match in varRegex.matches(in: ns as String, options: [], range: full) {
                let r = match.range
                if isExcluded(r.location, in: excluded) { continue }
                textStorage.addAttribute(.foregroundColor, value: Theme.constant, range: r)
            }
        }

        if config.preprocessor, let pre = try? NSRegularExpression(pattern: "(?m)^[ \\t]*#[ \\t]*[A-Za-z_]+", options: []) {
            for match in pre.matches(in: ns as String, options: [], range: full) {
                if isExcluded(match.range.location, in: excluded) { continue }
                textStorage.addAttribute(.foregroundColor, value: Theme.preprocessor, range: match.range)
            }
        }

        if config.html {
            applyHTML(textStorage, ns: ns, full: full, excluded: excluded)
        }
        if config.css {
            applyCSS(textStorage, ns: ns, full: full)
        }
        if config.jsonKeys {
            applyRegex(textStorage, ns: ns, full: full, pattern: "\"(?:[^\"\\\\\\n]|\\\\.)*\"(?=\\s*:)", color: Theme.tag)
        }
        if config.yamlKeys {
            applyRegex(textStorage, ns: ns, full: full, pattern: "(?m)^[ \\t]*(?:-[ \\t]+)?([A-Za-z0-9_.-]+)(?=[ \\t]*:)", color: Theme.attribute)
        }
        if config.iniKeys {
            applyRegex(textStorage, ns: ns, full: full, pattern: "(?m)^[ \\t]*\\[[^\\]\\n]+\\]", color: Theme.tag)
            applyRegex(textStorage, ns: ns, full: full, pattern: "(?m)^[ \\t]*[A-Za-z0-9_.-]+(?=[ \\t]*[=:])", color: Theme.attribute)
        }
        if config.tex {
            applyRegex(textStorage, ns: ns, full: full, pattern: "\\\\[A-Za-z@]+", color: Theme.keyword)
        }
        if config.makefile {
            applyRegex(textStorage, ns: ns, full: full, pattern: "(?m)^[A-Za-z0-9_.-]+(?=[ \\t]*:)", color: Theme.tag)
            applyRegex(textStorage, ns: ns, full: full, pattern: "\\$\\([^)\\n]+\\)|\\$[A-Za-z@<^?*]", color: Theme.constant)
        }
        if config.dockerfile {
            applyRegex(textStorage, ns: ns, full: full, pattern: "(?mi)^[ \\t]*(FROM|RUN|CMD|LABEL|EXPOSE|ENV|ADD|COPY|ENTRYPOINT|VOLUME|USER|WORKDIR|ARG|ONBUILD|STOPSIGNAL|HEALTHCHECK|SHELL|AS)(?=\\s|$)", color: Theme.keyword)
        }
        textStorage.endEditing()
    }

    // MARK: - Regex helpers

    private static let identifierRegex = try! NSRegularExpression(pattern: "[A-Za-z_][A-Za-z0-9_]*", options: [])
    private static let numberRegex = try? NSRegularExpression(
        pattern: "(?<![A-Za-z0-9_$])(0[xX][0-9A-Fa-f_]+|0[bB][01_]+|0[oO][0-7_]+|[0-9][0-9_]*(?:\\.[0-9][0-9_]*)?(?:[eE][+-]?[0-9]+)?)[fFlLuU]+\\b|(?<![A-Za-z0-9_$])(0[xX][0-9A-Fa-f_]+|0[bB][01_]+|0[oO][0-7_]+|[0-9][0-9_]*(?:\\.[0-9][0-9_]*)?(?:[eE][+-]?[0-9]+)?)(?![A-Za-z0-9_])",
        options: [])
    private static let variableRegex = try? NSRegularExpression(
        pattern: "\\$\\{?[A-Za-z_][A-Za-z0-9_]*\\}?|@[A-Za-z_][A-Za-z0-9_]*",
        options: [])

    private static func applyRegex(_ storage: NSTextStorage, ns: NSString, full: NSRange, pattern: String,
                                   color: NSColor, options: NSRegularExpression.Options = [.anchorsMatchLines]) {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: options) else { return }
        for match in regex.matches(in: ns as String, options: [], range: full) {
            storage.addAttribute(.foregroundColor, value: color, range: match.range)
        }
    }

    private static func isFunctionCall(after index: Int, in ns: NSString, limit: Int) -> Bool {
        var i = index
        var skipped = 0
        while i < limit && ns.character(at: i) == 32 && skipped < 3 {
            i += 1
            skipped += 1
        }
        return i < limit && ns.character(at: i) == 40 // (
    }

    // MARK: - Excluded ranges (comments + strings)

    private static func isExcluded(_ location: Int, in ranges: [NSRange]) -> Bool {
        guard !ranges.isEmpty else { return false }
        var low = 0
        var high = ranges.count - 1
        while low <= high {
            let mid = (low + high) / 2
            let r = ranges[mid]
            if location < r.location {
                high = mid - 1
            } else if location >= r.upperBound {
                low = mid + 1
            } else {
                return true
            }
        }
        return false
    }

    private static func hasPrefix(_ token: String, _ ns: NSString, at index: Int, limit: Int) -> Bool {
        let units = Array(token.utf16)
        if index + units.count > limit { return false }
        for (offset, unit) in units.enumerated() where ns.character(at: index + offset) != unit {
            return false
        }
        return true
    }

    private static func scanCommentsAndStrings(_ storage: NSTextStorage, ns: NSString,
                                               config: SyntaxConfig, excluded: inout [NSRange]) {
        let n = ns.length
        var i = 0

        func mark(_ range: NSRange, _ color: NSColor) {
            storage.addAttribute(.foregroundColor, value: color, range: range)
            excluded.append(range)
        }

        while i < n {
            let ch = ns.character(at: i)
            var handled = false

            if ch == 47 || ch == 35 || ch == 45 || ch == 59 || ch == 37 || ch == 39 || ch == 82 || ch == 114 || ch == 58 {
                for token in config.lineComments where hasPrefix(token, ns, at: i, limit: n) {
                    if token == "REM" {
                        // Avoid matching REM in the middle of a word.
                        if i > 0 {
                            let prev = ns.character(at: i - 1)
                            if prev != 10 && prev != 13 && prev != 32 && prev != 9 { continue }
                        }
                    }
                    let newline = ns.range(of: "\n", options: [], range: NSRange(location: i, length: n - i)).location
                    let end = newline == NSNotFound ? n : newline
                    mark(NSRange(location: i, length: end - i), Theme.comment)
                    i = end
                    handled = true
                    break
                }
            }
            if handled { continue }

            for (start, end) in config.blockComments where hasPrefix(start, ns, at: i, limit: n) {
                let startLen = (start as NSString).length
                let endLen = (end as NSString).length
                let searchRange = NSRange(location: i + startLen, length: n - i - startLen)
                let found = ns.range(of: end, options: [], range: searchRange).location
                let stop = found == NSNotFound ? n : found + endLen
                mark(NSRange(location: i, length: stop - i), Theme.comment)
                i = stop
                handled = true
                break
            }
            if handled { continue }

            if ch == 34 || ch == 39 || ch == 96 {
                let isDouble = ch == 34
                let isSingle = ch == 39
                let isBacktick = ch == 96
                if (isSingle && !config.singleQuotes && !config.tripleQuotes) || (isBacktick && !config.backtickStrings) {
                    i += 1
                    continue
                }
                let tripleDouble = isDouble && config.tripleQuotes && i + 2 < n
                    && ns.character(at: i + 1) == 34 && ns.character(at: i + 2) == 34
                let tripleSingle = isSingle && config.tripleQuotes && i + 2 < n
                    && ns.character(at: i + 1) == 39 && ns.character(at: i + 2) == 39
                let triple = tripleDouble || tripleSingle
                let multiline = triple || isBacktick
                var j = i + (triple ? 3 : 1)
                while j < n {
                    let cj = ns.character(at: j)
                    if cj == 92 { // backslash escape
                        j += 2
                        continue
                    }
                    if triple {
                        if cj == ch && j + 2 < n && ns.character(at: j + 1) == ch && ns.character(at: j + 2) == ch {
                            j += 3
                            break
                        }
                    } else if isBacktick {
                        if cj == 96 {
                            j += 1
                            break
                        }
                    } else {
                        if cj == ch {
                            j += 1
                            break
                        }
                        if cj == 10 || cj == 13 {
                            break
                        }
                    }
                    j += 1
                }
                let end = min(j, n)
                mark(NSRange(location: i, length: end - i), Theme.string)
                i = end
                continue
            }
            i += 1
        }
    }

    // MARK: - HTML / CSS specials

    private static func applyHTML(_ storage: NSTextStorage, ns: NSString, full: NSRange, excluded: [NSRange]) {
        let tagRegex = try? NSRegularExpression(pattern: "</?[A-Za-z][A-Za-z0-9:_-]*|</?[!?][A-Za-z-]*|/?>", options: [])
        if let tagRegex {
            for match in tagRegex.matches(in: ns as String, options: [], range: full) {
                if isExcluded(match.range.location, in: excluded) { continue }
                storage.addAttribute(.foregroundColor, value: Theme.tag, range: match.range)
            }
        }
        let attrRegex = try? NSRegularExpression(pattern: "\\b([A-Za-z_:@][-A-Za-z0-9_:.@]*)(?=\\s*=)", options: [])
        if let attrRegex {
            for match in attrRegex.matches(in: ns as String, options: [], range: full) {
                if isExcluded(match.range.location, in: excluded) { continue }
                storage.addAttribute(.foregroundColor, value: Theme.attribute, range: match.range(at: 1))
            }
        }
    }

    private static func applyCSS(_ storage: NSTextStorage, ns: NSString, full: NSRange) {
        applyRegex(storage, ns: ns, full: full, pattern: "(?m)^[ \\t]*([-A-Za-z]+)(?=[ \\t]*:)", color: Theme.attribute)
        applyRegex(storage, ns: ns, full: full, pattern: "@[-A-Za-z]+", color: Theme.keyword)
        applyRegex(storage, ns: ns, full: full, pattern: "#[0-9A-Fa-f]{3,8}\\b", color: Theme.number)
        applyRegex(storage, ns: ns, full: full, pattern: "[.#][A-Za-z_][-A-Za-z0-9_]*", color: Theme.type)
    }

    // MARK: - Markdown / Diff

    private static func highlightMarkdown(_ storage: NSTextStorage, ns: NSString, full: NSRange, font: NSFont) {
        let text = ns as String

        func apply(_ pattern: String, _ color: NSColor, bold: Bool = false, italic: Bool = false) {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: [.anchorsMatchLines]) else { return }
            for match in regex.matches(in: text, options: [], range: full) {
                let r = match.range
                storage.addAttribute(.foregroundColor, value: color, range: r)
                if bold || italic {
                    var traits: NSFontTraitMask = []
                    if bold { traits.insert(.boldFontMask) }
                    if italic { traits.insert(.italicFontMask) }
                    let converted = NSFontManager.shared.convert(font, toHaveTrait: traits)
                    storage.addAttribute(.font, value: converted, range: r)
                }
            }
        }

        apply("(?s)```[^\\n]*\\n.*?```", Theme.string)
        apply("`[^`\\n]+`", Theme.string)
        apply("(?m)^#{1,6} .*$", Theme.keyword, bold: true)
        apply("(?m)^ {0,3}(?:---+|===+|\\*\\*\\*+|___+)[ \\t]*$", Theme.comment)
        apply("(?m)^[ \\t]*>.*$", Theme.comment, italic: true)
        apply("\\*\\*[^*\\n]+\\*\\*", Theme.keyword, bold: true)
        apply("__[^_\\n]+__", Theme.keyword, bold: true)
        apply("(?<!\\*)\\*[^*\\n]+\\*(?!\\*)", Theme.keyword, italic: true)
        apply("(?<!_)_[^_\\n]+_(?!_)", Theme.keyword, italic: true)
        apply("!?\\[[^\\]\\n]*\\]\\([^)\\n]+\\)", Theme.function)
        apply("(?m)^[ \\t]*[-*+][ \\t]+", Theme.tag)
        apply("(?m)^[ \\t]*[0-9]+\\.[ \\t]+", Theme.tag)
        apply("(?m)^[ \\t]*\\|.*\\|[ \\t]*$", Theme.type)
    }

    private static func highlightDiff(_ storage: NSTextStorage, ns: NSString, full: NSRange) {
        let text = ns as String
        if let regex = try? NSRegularExpression(pattern: "(?m)^\\+.*$", options: [.anchorsMatchLines]) {
            for m in regex.matches(in: text, options: [], range: full) {
                storage.addAttribute(.foregroundColor, value: Theme.string, range: m.range)
            }
        }
        if let regex = try? NSRegularExpression(pattern: "(?m)^-.*$", options: [.anchorsMatchLines]) {
            for m in regex.matches(in: text, options: [], range: full) {
                storage.addAttribute(.foregroundColor, value: Theme.tag, range: m.range)
            }
        }
        applyRegex(storage, ns: ns, full: full, pattern: "(?m)^@@.*$", color: Theme.preprocessor)
        applyRegex(storage, ns: ns, full: full, pattern: "(?m)^(diff|index|---|\\+\\+\\+).*$", color: Theme.comment)
    }

    // MARK: - Language configurations

    private static func w(_ s: String) -> Set<String> {
        Set(s.split(whereSeparator: { $0.isWhitespace }).map(String.init))
    }

    private static func config(for language: Language) -> SyntaxConfig {
        var c = SyntaxConfig()
        switch language {
        case .plainText:
            break

        case .c:
            c.keywords = w("auto break case const continue default do else enum extern for goto if inline register restrict return sizeof static struct switch typedef union volatile while _Alignas _Alignof _Atomic _Generic _Noreturn _Static_assert _Thread_local")
            c.types = w("void char short int long float double signed unsigned bool _Bool size_t ssize_t ptrdiff_t int8_t int16_t int32_t int64_t uint8_t uint16_t uint32_t uint64_t FILE va_list")
            c.constants = w("NULL true false")
            c.lineComments = ["//"]
            c.blockComments = [("/*", "*/")]
            c.preprocessor = true

        case .cpp:
            c.keywords = w("alignas alignof and and_eq asm auto bitand bitor break case catch class compl concept const consteval constexpr constinit const_cast continue co_await co_return co_yield decltype default delete do dynamic_cast else enum explicit export extern for friend goto if inline mutable namespace new noexcept not not_eq operator or or_eq override final private protected public register reinterpret_cast requires return sizeof static static_assert static_cast struct switch template this thread_local throw try typedef typeid typename union using virtual volatile while xor xor_eq")
            c.types = w("void char char8_t char16_t char32_t wchar_t short int long float double signed unsigned bool size_t ssize_t ptrdiff_t int8_t int16_t int32_t int64_t uint8_t uint16_t uint32_t uint64_t string vector map set unordered_map unordered_set array pair optional variant tuple shared_ptr unique_ptr weak_ptr FILE std")
            c.constants = w("NULL nullptr true false this")
            c.lineComments = ["//"]
            c.blockComments = [("/*", "*/")]
            c.preprocessor = true

        case .objectiveC:
            c.keywords = w("auto break case const continue default do else enum extern for goto if inline register restrict return sizeof static struct switch typedef union volatile while @interface @implementation @end @protocol @property @synthesize @dynamic @class @selector @encode @try @catch @finally @throw @synchronized @autoreleasepool @optional @required @public @private @protected @package id self super nil YES NO in out inout bycopy byref oneway")
            c.types = w("void char short int long float double signed unsigned bool BOOL NSInteger NSUInteger CGFloat size_t int8_t int16_t int32_t int64_t uint8_t uint16_t uint32_t uint64_t NSString NSArray NSDictionary NSMutableArray NSMutableDictionary NSObject NSNumber NSData NSURL NSView NSWindow NSColor NSFont")
            c.constants = w("nil NULL true false")
            c.lineComments = ["//"]
            c.blockComments = [("/*", "*/")]
            c.preprocessor = true

        case .swift:
            c.keywords = w("associatedtype class deinit enum extension fileprivate func import init inout internal let open operator private precedencegroup protocol public rethrows static struct subscript typealias var break case catch continue default defer do else fallthrough for guard if in repeat return throw switch where while Any as async await false is nil self Self super throws true try some any actor nonisolated isolated consuming borrowing macro package")
            c.types = w("Int Int8 Int16 Int32 Int64 UInt UInt8 UInt16 UInt32 UInt64 Float Double CGFloat Bool String Character Substring Array Dictionary Set Optional Result Error Void Never Data Date URL NSRange NSView NSWindow NSString NSFont NSColor")
            c.constants = w("nil true false self Self")
            c.lineComments = ["//"]
            c.blockComments = [("/*", "*/")]
            c.tripleQuotes = true

        case .python:
            c.keywords = w("and as assert async await break class continue def del elif else except finally for from global if import in is lambda nonlocal not or pass raise return try while with yield match case")
            c.types = w("int float complex str bytes bool list tuple dict set frozenset object type range len print open enumerate zip map filter sum min max sorted reversed any all isinstance issubclass getattr setattr hasattr super property staticmethod classmethod Exception ValueError TypeError KeyError IndexError")
            c.constants = w("True False None self cls NotImplemented Ellipsis __name__ __main__")
            c.lineComments = ["#"]
            c.tripleQuotes = true

        case .javascript:
            c.keywords = w("break case catch class const continue debugger default delete do else export extends finally for function if import in instanceof let new return super switch this throw try typeof var void while with yield async await of static get set from as")
            c.types = w("Object Array String Number Boolean Function Symbol BigInt RegExp Date Error Promise Map Set WeakMap WeakSet JSON Math console window document globalThis undefined")
            c.constants = w("true false null undefined NaN Infinity this super")
            c.lineComments = ["//"]
            c.blockComments = [("/*", "*/")]
            c.backtickStrings = true

        case .typescript:
            c.keywords = w("break case catch class const continue debugger default delete do else export extends finally for function if import in instanceof let new return super switch this throw try typeof var void while with yield async await of static get set from as type interface enum implements private public protected readonly abstract declare namespace module keyof infer is asserts satisfies override")
            c.types = w("string number boolean any unknown never void object symbol bigint Object Array String Number Boolean Function Promise Map Set WeakMap WeakSet RegExp Date Error Partial Required Readonly Record Pick Omit Exclude Extract NonNullable ReturnType Parameters JSON Math console window document undefined")
            c.constants = w("true false null undefined NaN Infinity this super")
            c.lineComments = ["//"]
            c.blockComments = [("/*", "*/")]
            c.backtickStrings = true

        case .java:
            c.keywords = w("abstract assert boolean break byte case catch char class const continue default do double else enum extends final finally float for goto if implements import instanceof int interface long native new package private protected public return short static strictfp super switch synchronized this throw throws transient try void volatile while var record sealed permits yield true false null")
            c.types = w("String Integer Long Double Float Boolean Character Byte Short Object List ArrayList Map HashMap Set HashSet Collection Collections Optional Stream Math System Thread Exception RuntimeException IOException")
            c.constants = w("true false null this super")
            c.lineComments = ["//"]
            c.blockComments = [("/*", "*/")]
            c.tripleQuotes = true

        case .csharp:
            c.keywords = w("abstract as base bool break byte case catch char checked class const continue decimal default delegate do double else enum event explicit extern false finally fixed float for foreach goto if implicit in int interface internal is lock long namespace new null object operator out override params private protected public readonly ref return sbyte sealed short sizeof stackalloc static string struct switch this throw true try typeof uint ulong unchecked unsafe ushort using virtual void volatile while var async await dynamic get set init record with where yield nameof partial required")
            c.types = w("String Int32 Int64 Double Single Boolean Char Byte Object List Dictionary HashSet IEnumerable IList Array Task Exception Console Math DateTime Guid")
            c.constants = w("true false null this base value")
            c.lineComments = ["//"]
            c.blockComments = [("/*", "*/")]
            c.preprocessor = true

        case .kotlin:
            c.keywords = w("as break class continue do else false for fun if in interface is null object package return super this throw true try typealias typeof val var when while by catch constructor delegate dynamic field file finally get import init param property receiver set setparam where actual abstract annotation companion const crossinline data enum expect external final infix inline inner internal lateinit noinline open operator out override private protected public reified sealed suspend tailrec vararg")
            c.types = w("Int Long Double Float Boolean Char String Unit Any Nothing List MutableList Map MutableMap Set Array Pair Triple")
            c.constants = w("true false null this super")
            c.lineComments = ["//"]
            c.blockComments = [("/*", "*/")]
            c.tripleQuotes = true

        case .scala:
            c.keywords = w("abstract case catch class def do else extends false final finally for forSome if implicit import lazy match new null object override package private protected return sealed super this throw trait true try type val var while with yield given using enum export extension then")
            c.types = w("Int Long Double Float Boolean Char String Unit Any Nothing List Seq Map Set Option Some None Either Left Right Future Array")
            c.lineComments = ["//"]
            c.blockComments = [("/*", "*/")]
            c.tripleQuotes = true

        case .groovy:
            c.keywords = w("abstract as assert break case catch class const continue def default do else enum extends final finally for goto if implements import in instanceof interface native new package private protected public return static strictfp super switch synchronized this throw throws trait transient try var void volatile while def")
            c.types = w("String Integer Long Double Float Boolean Object List Map Set Closure GString")
            c.lineComments = ["//"]
            c.blockComments = [("/*", "*/")]
            c.tripleQuotes = true

        case .dart:
            c.keywords = w("abstract as assert async await break case catch class const continue covariant default deferred do dynamic else enum export extends extension external factory false final finally for Function get hide if implements import in interface is late library mixin new null on operator part required rethrow return set show static super switch sync this throw true try typedef var void while with yield")
            c.types = w("int double num bool String List Map Set Future Stream Iterable Object dynamic Duration DateTime")
            c.lineComments = ["//"]
            c.blockComments = [("/*", "*/")]
            c.tripleQuotes = true

        case .go:
            c.keywords = w("break default func interface select case defer go map struct chan else goto package switch const fallthrough if range type continue for import return var")
            c.types = w("bool byte complex64 complex128 error float32 float64 int int8 int16 int32 int64 rune string uint uint8 uint16 uint32 uint64 uintptr any comparable")
            c.constants = w("true false iota nil")
            c.lineComments = ["//"]
            c.blockComments = [("/*", "*/")]
            c.backtickStrings = true

        case .rust:
            c.keywords = w("as async await break const continue crate dyn else enum extern false fn for if impl in let loop match mod move mut pub ref return self Self static struct super trait true type unsafe use where while")
            c.types = w("bool char str i8 i16 i32 i64 i128 isize u8 u16 u32 u64 u128 usize f32 f64 String Vec Option Some None Result Ok Err Box Rc Arc Cell RefCell HashMap HashSet")
            c.lineComments = ["//"]
            c.blockComments = [("/*", "*/")]

        case .zig:
            c.keywords = w("const var fn struct enum union error if else switch while for break continue return defer errdefer try catch orelse and or null undefined true false comptime inline export extern pub usingnamespace asm unreachable")
            c.types = w("i8 i16 i32 i64 i128 isize u8 u16 u32 u64 u128 usize f16 f32 f64 f128 bool void anytype type noreturn")
            c.lineComments = ["//"]

        case .nim:
            c.keywords = w("addr and as asm bind block break case cast concept const continue converter defer discard distinct div do elif else end enum except export finally for from func generic if import in include interface is isnot iterator let macro method mixin mod nil not notin object of or out proc ptr raise ref return shl shr static template try tuple type using var when while xor yield")
            c.types = w("int int8 int16 int32 int64 uint uint8 uint16 uint32 uint64 float float32 float64 bool char string seq array set Table")
            c.lineComments = ["#"]

        case .julia:
            c.keywords = w("abstract type baremodule begin break catch const continue do else elseif end export false finally for function global if import let local macro module mutable primitive quote return struct true try using while where in isa")
            c.types = w("Int Int64 Float64 Bool String Char Vector Matrix Array Dict Tuple NamedTuple Nothing Any")
            c.lineComments = ["#"]
            c.tripleQuotes = true

        case .php:
            c.keywords = w("abstract and array as break callable case catch class clone const continue declare default do echo else elseif empty enddeclare endfor endforeach endif endswitch endwhile eval exit extends final finally fn for foreach function global goto if implements include include_once instanceof insteadof interface isset list match namespace new or print private protected public readonly require require_once return static switch throw trait try unset use var while xor yield")
            c.types = w("int float string bool array object iterable void mixed callable resource null self parent static")
            c.lineComments = ["//", "#"]
            c.blockComments = [("/*", "*/")]
            c.variables = true

        case .ruby:
            c.keywords = w("alias and begin break case class def defined do else elsif end ensure false for if in module next nil not or redo rescue retry return self super then true undef unless until when while yield require require_relative attr_accessor attr_reader attr_writer include extend private protected public")
            c.types = w("String Integer Float Array Hash Symbol Proc Class Module Object Regexp Range Time File IO")
            c.lineComments = ["#"]
            c.variables = true

        case .perl:
            c.keywords = w("my our local sub if elsif else unless while until for foreach do last next redo goto return package use require no BEGIN END and or not eq ne lt gt le ge cmp")
            c.types = w("print printf say open close chomp chop split join push pop shift unshift keys values each sort map grep die warn scalar")
            c.lineComments = ["#"]
            c.variables = true
            c.singleQuotes = true

        case .lua:
            c.keywords = w("and break do else elseif end false for function goto if in local nil not or repeat return then true until while")
            c.types = w("print pairs ipairs tonumber tostring type table string math io os require setmetatable getmetatable pcall error assert")
            c.lineComments = ["--"]
            c.blockComments = [("--[[", "]]")]

        case .r:
            c.keywords = w("if else repeat while function for in next break return library require TRUE FALSE NULL Inf NaN NA")
            c.types = w("c list vector matrix data.frame factor numeric character logical integer complex print cat paste ggplot aes")
            c.lineComments = ["#"]
            c.blockComments = [("#", "#")]

        case .elixir:
            c.keywords = w("def defp defmodule defmacro defstruct do end fn if unless else case cond with for try catch rescue after receive send raise quote unquote import alias require use true false nil when and or not in")
            c.types = w("String Integer Float List Map Tuple Atom Keyword Enum IO Kernel")
            c.lineComments = ["#"]

        case .haskell:
            c.keywords = w("as case class data default deriving do else family forall foreign hiding if import in infix infixl infixr instance let mdo module newtype of qualified rec then type where")
            c.types = w("Int Integer Float Double Bool Char String Maybe Either IO List Map Set")
            c.lineComments = ["--"]
            c.blockComments = [("{-", "-}")]

        case .clojure:
            c.keywords = w("def defn defn- defmacro defmethod defmulti defonce defprotocol defrecord defstruct deftype defvar fn if if-let if-not let letfn loop recur do when when-let when-not cond condp case and or not nil true false quote var try catch finally throw new set! ns in-ns require import use")
            c.types = w("str println print prn map filter reduce conj cons first rest next seq vec into assoc dissoc get nth count keys vals apply partial comp juxt")
            c.lineComments = [";"]

        case .erlang:
            c.keywords = w("after begin case catch cond end fun if let of receive try when and or not bnot div rem band bor bxor bsl bsr")
            c.lineComments = ["%"]
            c.singleQuotes = true

        case .html:
            c.lineComments = []
            c.blockComments = [("<!--", "-->")]
            c.html = true

        case .xml:
            c.lineComments = []
            c.blockComments = [("<!--", "-->")]
            c.html = true

        case .css:
            c.lineComments = []
            c.blockComments = [("/*", "*/")]
            c.css = true

        case .json:
            c.lineComments = ["//"]
            c.blockComments = [("/*", "*/")]
            c.jsonKeys = true
            c.constants = w("true false null")

        case .yaml:
            c.lineComments = ["#"]
            c.yamlKeys = true
            c.constants = w("true false null yes no on off")
            c.singleQuotes = true

        case .toml:
            c.lineComments = ["#"]
            c.iniKeys = true
            c.tripleQuotes = true

        case .markdown:
            c.markdown = true

        case .graphql:
            c.keywords = w("query mutation subscription fragment on type interface union enum input scalar schema extend directive implements repeatable")
            c.types = w("Int Float String Boolean ID")
            c.constants = w("true false null")
            c.lineComments = ["#"]
            c.tripleQuotes = true

        case .protobuf:
            c.keywords = w("syntax import package option message enum service rpc returns repeated optional required reserved extensions extend oneof map group to max stream returns")
            c.types = w("double float int32 int64 uint32 uint64 sint32 sint64 fixed32 fixed64 sfixed32 sfixed64 bool string bytes")
            c.lineComments = ["//"]

        case .sql:
            c.keywords = w("select from where and or not insert into values update set delete create table drop alter add column index primary key foreign references join inner left right full outer cross on as group by order having limit offset union all distinct case when then else end null is in like between exists default constraint unique check view trigger procedure function begin declare if while loop return returns")
            c.types = w("int integer bigint smallint tinyint decimal numeric float double real char varchar nvarchar text date datetime timestamp time boolean blob")
            c.constants = w("null true false")
            c.lineComments = ["--"]
            c.blockComments = [("/*", "*/")]
            c.caseInsensitive = true

        case .shell:
            c.keywords = w("if then else elif fi for while until do done case esac in function select time coproc break continue return exit export local readonly declare typeset unset shift source alias unalias eval exec trap set")
            c.types = w("echo printf read cd pwd test true false ls cat grep sed awk find xargs sort uniq head tail wc cut tr chmod chown mkdir rm cp mv touch sleep kill ps")
            c.lineComments = ["#"]
            c.variables = true

        case .batch:
            c.keywords = w("if else for in do goto call exit set setlocal endlocal echo rem pause shift exist defined errorlevel not equ neq lss leq gtr geq")
            c.lineComments = ["REM", "::"]
            c.caseInsensitive = true
            c.variables = true

        case .powershell:
            c.keywords = w("begin break catch class continue data define do dynamicparam else elseif end enum exit filter finally for foreach from function if in param process return switch throw trap try until using var while workflow")
            c.types = w("Write-Host Write-Output Get-ChildItem Get-Content Set-Content Get-Item Remove-Item New-Item Copy-Item Move-Item Select-Object Where-Object ForEach-Object Sort-Object Measure-Object Get-Process Start-Process Stop-Process")
            c.lineComments = ["#"]
            c.blockComments = [("<#", "#>")]
            c.variables = true
            c.caseInsensitive = true

        case .ini, .properties:
            c.lineComments = [";", "#"]
            c.iniKeys = true

        case .makefile:
            c.lineComments = ["#"]
            c.makefile = true
            c.variables = true

        case .cmake:
            c.keywords = w("cmake_minimum_required project add_executable add_library add_subdirectory target_link_libraries target_include_directories target_compile_options target_compile_definitions set unset option if elseif else endif foreach endforeach while endwhile function endfunction macro endmacro include find_package find_library find_path install message string list file configure_file get_filename_component return")
            c.types = w("PUBLIC PRIVATE INTERFACE REQUIRED COMPONENTS CONFIG QUIET STATIC SHARED MODULE OBJECT EXCLUDE_FROM_ALL")
            c.lineComments = ["#"]
            c.caseInsensitive = true
            c.variables = true

        case .dockerfile:
            c.lineComments = ["#"]
            c.dockerfile = true
            c.caseInsensitive = true
            c.variables = true

        case .diff:
            c.diff = true

        case .tex:
            c.lineComments = ["%"]
            c.tex = true
            c.singleQuotes = true

        case .asm:
            c.keywords = w("mov add sub mul imul div idiv inc dec and or xor not shl shr sar rol ror neg cmp test lea push pop call ret jmp je jne jz jnz jg jge jl jle ja jae jb jbe jc jnc loop int syscall nop hlt cli sti cld std rep repe repne")
            c.types = w("eax ebx ecx edx esi edi ebp esp rax rbx rcx rdx rsi rdi rbp rsp r8 r9 r10 r11 r12 r13 r14 r15 ax bx cx dx al ah bl bh cl ch dl dh")
            c.lineComments = [";"]
            c.caseInsensitive = true

        case .pascal:
            c.keywords = w("and array begin case const constructor destructor div do downto else end file for function goto if implementation in inherited inline interface label mod nil not object of operator or packed procedure program property record repeat set shl shr string then to type unit until uses var while with xor")
            c.types = w("integer real boolean char string byte word longint cardinal double single extended text")
            c.lineComments = ["//"]
            c.blockComments = [("{", "}"), ("(*", "*)")]
            c.caseInsensitive = true
            c.singleQuotes = true

        case .vb:
            c.keywords = w("and as byref byval call case catch class const continue declare default dim do each else elseif end enum erase error event exit false finally for friend function get global gosub goto handles if implements imports in inherits integer interface is let lib like long loop me mod module mustinherit mybase myclass namespace new next not nothing on operator option optional or overloads overridable overrides paramarray preserve private property protected public raiseevent readonly redim rem removeevent resume return select set shadows shared static step stop string structure sub synclock then throw to true try typeof until variant wend when while with withevents writeonly xor")
            c.types = w("Integer Long Single Double String Boolean Object Date Variant Byte Short Decimal")
            c.lineComments = ["'"]
            c.caseInsensitive = true

        case .fortran:
            c.keywords = w("program end subroutine function module contains use implicit none integer real complex character logical double precision dimension allocatable intent parameter call if then else elseif endif do enddo while select case endselect return stop print write read open close format common equivalence data save external intrinsic")
            c.lineComments = ["!"]
            c.caseInsensitive = true
            c.singleQuotes = true

        case .ada:
            c.keywords = w("abort abs abstract accept access aliased all and array at begin body case constant declare delay delta digits do else elsif end entry exception exit for function generic goto if in interface is limited loop mod new not null of or others out overriding package pragma private procedure protected raise range record rem renames requeue return reverse select separate some subtype synchronized tagged task terminate then type until use when while with xor")
            c.lineComments = ["--"]
            c.caseInsensitive = true

        case .cobol:
            c.keywords = w("accept add alter call cancel close compute continue delete display divide else end end-if end-perform end-read end-string end-write evaluate exit go goback if initialize inspect move multiply open perform read release return rewrite search set start stop string subtract unstring write working-storage division procedure identification data section pic picture value occurs")
            c.lineComments = []
            c.caseInsensitive = true
            c.singleQuotes = true

        case .vhdl:
            c.keywords = w("abs access after alias all and architecture array assert attribute begin block body buffer bus case component configuration constant disconnect downto else elsif end entity exit file for function generate generic group guarded if impure in inertial inout is label library linkage literal loop map mod nand new next nor not null of on open or others out package port postponed procedure process pure range record register reject rem report return rol ror select severity signal shared sla sll sra srl subtype then to transport type unaffected units until use variable wait when while with xnor xor")
            c.lineComments = ["--"]
            c.caseInsensitive = true

        case .verilog:
            c.keywords = w("always and assign automatic begin buf bufif0 bufif1 case casex casez cell cmos config deassign default defparam design disable edge else end endcase endconfig endfunction endgenerate endmodule endprimitive endspecify endtable endtask event for force forever fork function generate genvar highz0 highz1 if ifnone incdir include initial inout input instance integer join large liblist library localparam macromodule medium module nand negedge nmos nor noshowcancelled not notif0 notif1 or output parameter pmos posedge primitive pull0 pull1 pulldown pullup pulsestyle_onevent pulsestyle_ondetect rcmos real realtime reg release repeat rnmos rpmos rtran rtranif0 rtranif1 scalared showcancelled signed small specify specparam strong0 strong1 supply0 supply1 table task time tran tranif0 tranif1 tri tri0 tri1 triand trior trireg unsigned use vectored wait wand weak0 weak1 while wire wor xnor xor")
            c.lineComments = ["//"]
            c.blockComments = [("/*", "*/")]
            c.preprocessor = true
            c.caseInsensitive = true

        case .lisp:
            c.keywords = w("defun defvar defparameter defconstant defmacro defclass defmethod defgeneric defstruct lambda let let* if when unless cond case progn prog1 setq setf quote function loop do dolist dotimes return return-from block labels flet and or not null car cdr cons list append mapcar apply funcall")
            c.types = w("t nil")
            c.lineComments = [";"]
            c.blockComments = [("#|", "|#")]

        case .matlab:
            c.keywords = w("break case catch classdef continue else elseif end for function global if otherwise parfor persistent return spmd switch try while")
            c.types = w("double single logical char cell struct table string int8 int16 int32 int64 uint8 uint16 uint32 uint64")
            c.constants = w("true false pi Inf NaN eps i j")
            c.lineComments = ["%"]
            c.blockComments = [("%{", "%}")]
            c.singleQuotes = true
        }
        if c.lineComments.isEmpty, let token = language.lineCommentToken {
            if !c.html && !c.markdown && !c.diff && !c.tex && !c.makefile && !c.dockerfile {
                c.lineComments = [token]
            }
        }
        if c.caseInsensitive {
            c.keywords = Set(c.keywords.map { $0.lowercased() })
            c.types = Set(c.types.map { $0.lowercased() })
            c.constants = Set(c.constants.map { $0.lowercased() })
        }
        return c
    }
}
