import Foundation

enum Language: String, CaseIterable, Codable {
    case plainText
    case c, cpp, objectiveC, swift
    case python, javascript, typescript
    case java, csharp, kotlin, scala, groovy, dart
    case go, rust, zig, nim, julia
    case php, ruby, perl, lua, r, elixir, haskell, clojure, erlang
    case html, xml, css, json, yaml, toml, markdown, graphql, protobuf
    case sql, shell, batch, powershell
    case ini, properties, makefile, cmake, dockerfile, diff
    case tex, asm, pascal, vb, fortran, ada, cobol, vhdl, verilog, lisp, matlab

    var title: String {
        switch self {
        case .plainText: return L10n.t("Normal Text File")
        case .c: return "C"
        case .cpp: return "C++"
        case .objectiveC: return "Objective-C"
        case .swift: return "Swift"
        case .python: return "Python"
        case .javascript: return "JavaScript"
        case .typescript: return "TypeScript"
        case .java: return "Java"
        case .csharp: return "C#"
        case .kotlin: return "Kotlin"
        case .scala: return "Scala"
        case .groovy: return "Groovy"
        case .dart: return "Dart"
        case .go: return "Go"
        case .rust: return "Rust"
        case .zig: return "Zig"
        case .nim: return "Nim"
        case .julia: return "Julia"
        case .php: return "PHP"
        case .ruby: return "Ruby"
        case .perl: return "Perl"
        case .lua: return "Lua"
        case .r: return "R"
        case .elixir: return "Elixir"
        case .haskell: return "Haskell"
        case .clojure: return "Clojure"
        case .erlang: return "Erlang"
        case .html: return "HTML"
        case .xml: return "XML"
        case .css: return "CSS"
        case .json: return "JSON"
        case .yaml: return "YAML"
        case .toml: return "TOML"
        case .markdown: return "Markdown"
        case .graphql: return "GraphQL"
        case .protobuf: return "Protocol Buffers"
        case .sql: return "SQL"
        case .shell: return "Shell Script"
        case .batch: return "Batch"
        case .powershell: return "PowerShell"
        case .ini: return "INI"
        case .properties: return "Properties"
        case .makefile: return "Makefile"
        case .cmake: return "CMake"
        case .dockerfile: return "Dockerfile"
        case .diff: return "Diff"
        case .tex: return "TeX / LaTeX"
        case .asm: return "Assembly"
        case .pascal: return "Pascal"
        case .vb: return "Visual Basic"
        case .fortran: return "Fortran"
        case .ada: return "Ada"
        case .cobol: return "COBOL"
        case .vhdl: return "VHDL"
        case .verilog: return "Verilog"
        case .lisp: return "Lisp"
        case .matlab: return "MATLAB"
        }
    }

    var lineCommentToken: String? {
        switch self {
        case .python, .shell, .yaml, .toml, .ruby, .perl, .r, .makefile, .cmake, .dockerfile, .elixir, .julia, .nim:
            return "#"
        case .javascript, .typescript, .java, .csharp, .kotlin, .scala, .groovy, .dart, .go, .rust, .zig, .php, .swift, .objectiveC:
            return "//"
        case .c, .cpp, .css, .json, .protobuf, .graphql:
            return "//"
        case .sql, .lua, .haskell, .ada, .vhdl:
            return "--"
        case .ini, .properties:
            return ";"
        case .batch:
            return "REM"
        case .tex:
            return "%"
        case .asm:
            return ";"
        case .pascal, .fortran, .matlab, .erlang:
            return "%"
        case .vb:
            return "'"
        case .lisp, .clojure:
            return ";"
        case .html, .xml, .markdown, .diff, .cobol, .verilog:
            return nil
        default:
            return nil
        }
    }

    static func detect(fileName: String) -> Language {
        let lower = fileName.lowercased()
        let base = (lower as NSString).lastPathComponent
        if let exact = exactNames[base] { return exact }
        let ext = (lower as NSString).pathExtension
        if let lang = byExtension[ext] { return lang }
        return .plainText
    }

    private static let exactNames: [String: Language] = [
        "makefile": .makefile, "gnumakefile": .makefile,
        "dockerfile": .dockerfile, "containerfile": .dockerfile,
        "cmakelists.txt": .cmake,
        ".gitignore": .shell, ".bashrc": .shell, ".zshrc": .shell, ".profile": .shell,
        ".bash_profile": .shell, ".zprofile": .shell, ".env": .shell,
        "gemfile": .ruby, "rakefile": .ruby, "podfile": .ruby,
        "package.json": .json, "tsconfig.json": .json,
        ".editorconfig": .ini, "cargo.toml": .toml, "pyproject.toml": .toml
    ]

    private static let byExtension: [String: Language] = [
        "c": .c, "h": .c,
        "cpp": .cpp, "cc": .cpp, "cxx": .cpp, "hpp": .cpp, "hh": .cpp, "hxx": .cpp, "ino": .cpp,
        "m": .objectiveC, "mm": .objectiveC,
        "swift": .swift,
        "py": .python, "pyw": .python, "pyi": .python,
        "js": .javascript, "mjs": .javascript, "cjs": .javascript, "jsx": .javascript,
        "ts": .typescript, "tsx": .typescript, "mts": .typescript,
        "java": .java,
        "cs": .csharp,
        "kt": .kotlin, "kts": .kotlin,
        "scala": .scala, "sc": .scala,
        "groovy": .groovy, "gradle": .groovy,
        "dart": .dart,
        "go": .go,
        "rs": .rust,
        "zig": .zig,
        "nim": .nim,
        "jl": .julia,
        "php": .php, "phtml": .php,
        "rb": .ruby, "gemspec": .ruby,
        "pl": .perl, "pm": .perl,
        "lua": .lua,
        "r": .r,
        "ex": .elixir, "exs": .elixir,
        "hs": .haskell, "lhs": .haskell,
        "clj": .clojure, "cljs": .clojure, "cljc": .clojure, "edn": .clojure,
        "erl": .erlang, "hrl": .erlang,
        "html": .html, "htm": .html, "xhtml": .html, "vue": .html, "svelte": .html, "ejs": .html,
        "xml": .xml, "xib": .xml, "storyboard": .xml, "plist": .xml, "svg": .xml,
        "xsl": .xml, "xsd": .xml, "rss": .xml, "xaml": .xml, "csproj": .xml, "ui": .xml,
        "css": .css, "scss": .css, "sass": .css, "less": .css, "styl": .css,
        "json": .json, "jsonc": .json, "json5": .json, "geojson": .json, "webmanifest": .json,
        "yml": .yaml, "yaml": .yaml,
        "toml": .toml,
        "md": .markdown, "markdown": .markdown, "mdown": .markdown, "mkd": .markdown,
        "graphql": .graphql, "gql": .graphql,
        "proto": .protobuf,
        "sql": .sql, "ddl": .sql, "dml": .sql,
        "sh": .shell, "bash": .shell, "zsh": .shell, "ksh": .shell, "fish": .shell, "command": .shell,
        "bat": .batch, "cmd": .batch,
        "ps1": .powershell, "psm1": .powershell, "psd1": .powershell,
        "ini": .ini, "cfg": .ini, "conf": .ini, "desktop": .ini, "service": .ini,
        "properties": .properties,
        "mk": .makefile, "mak": .makefile,
        "cmake": .cmake,
        "dockerfile": .dockerfile,
        "diff": .diff, "patch": .diff,
        "tex": .tex, "sty": .tex, "cls": .tex, "bib": .tex, "ltx": .tex,
        "asm": .asm, "s": .asm, "nasm": .asm,
        "pas": .pascal, "pp": .pascal, "dpr": .pascal,
        "vb": .vb, "vbs": .vb, "bas": .vb,
        "f": .fortran, "f90": .fortran, "f95": .fortran, "f03": .fortran, "for": .fortran,
        "adb": .ada, "ads": .ada,
        "cob": .cobol, "cbl": .cobol,
        "vhd": .vhdl, "vhdl": .vhdl, "sv": .verilog, "v": .verilog,
        "lisp": .lisp, "lsp": .lisp, "el": .lisp, "scm": .lisp, "rkt": .lisp,
        "m2": .matlab
    ]
}
