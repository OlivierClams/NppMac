import Foundation

enum LineEnding: String, Codable, CaseIterable {
    case lf
    case crlf
    case cr

    var sequence: String {
        switch self {
        case .lf: return "\n"
        case .crlf: return "\r\n"
        case .cr: return "\r"
        }
    }

    var displayName: String {
        switch self {
        case .lf: return "LF"
        case .crlf: return "CRLF"
        case .cr: return "CR"
        }
    }

    var longName: String {
        switch self {
        case .lf: return "Unix (LF)"
        case .crlf: return "Windows (CRLF)"
        case .cr: return "Macintosh (CR)"
        }
    }

    static func detect(in text: String) -> LineEnding {
        let ns = text as NSString
        var lf = 0
        var crlf = 0
        var cr = 0
        let length = ns.length
        var i = 0
        while i < length {
            let c = ns.character(at: i)
            if c == 13 {
                if i + 1 < length && ns.character(at: i + 1) == 10 {
                    crlf += 1
                    i += 1
                } else {
                    cr += 1
                }
            } else if c == 10 {
                lf += 1
            }
            i += 1
        }
        if crlf >= lf && crlf >= cr && crlf > 0 { return .crlf }
        if cr > lf && cr > crlf { return .cr }
        return .lf
    }
}
