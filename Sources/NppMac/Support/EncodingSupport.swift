import Foundation

struct TextEncoding: Equatable {
    let name: String
    let encoding: String.Encoding
    let bom: Data

    static let utf8 = TextEncoding(name: "UTF-8", encoding: .utf8, bom: Data())
    static let utf8BOM = TextEncoding(name: "UTF-8 with BOM", encoding: .utf8,
                                      bom: Data([0xEF, 0xBB, 0xBF]))
    static let utf16LE = TextEncoding(name: "UTF-16 LE", encoding: .utf16LittleEndian, bom: Data())
    static let utf16LEBOM = TextEncoding(name: "UTF-16 LE with BOM", encoding: .utf16LittleEndian,
                                         bom: Data([0xFF, 0xFE]))
    static let utf16BE = TextEncoding(name: "UTF-16 BE", encoding: .utf16BigEndian, bom: Data())
    static let utf16BEBOM = TextEncoding(name: "UTF-16 BE with BOM", encoding: .utf16BigEndian,
                                         bom: Data([0xFE, 0xFF]))
    static let latin1 = TextEncoding(name: "ISO-8859-1", encoding: .isoLatin1, bom: Data())
    static let latin15 = TextEncoding(name: "ISO-8859-15",
                                      encoding: String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(CFStringEncodings.isoLatin9.rawValue))),
                                      bom: Data())
    static let windows1252 = TextEncoding(name: "Windows-1252", encoding: .windowsCP1252, bom: Data())
    static let windows1251 = TextEncoding(name: "Windows-1251", encoding: .windowsCP1251, bom: Data())
    static let windows1250 = TextEncoding(name: "Windows-1250", encoding: .windowsCP1250, bom: Data())
    static let macRoman = TextEncoding(name: "Mac Roman", encoding: .macOSRoman, bom: Data())
    static let ascii = TextEncoding(name: "ASCII", encoding: .ascii, bom: Data())

    static let shiftJIS = TextEncoding(name: "Shift-JIS",
                                       encoding: String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(CFStringEncodings.shiftJIS.rawValue))),
                                       bom: Data())
    static let eucJP = TextEncoding(name: "EUC-JP",
                                    encoding: String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(CFStringEncodings.EUC_JP.rawValue))),
                                    bom: Data())
    static let gb18030 = TextEncoding(name: "GB18030",
                                      encoding: String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue))),
                                      bom: Data())
    static let big5 = TextEncoding(name: "Big5",
                                   encoding: String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(CFStringEncodings.big5.rawValue))),
                                   bom: Data())
    static let eucKR = TextEncoding(name: "EUC-KR",
                                    encoding: String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(CFStringEncodings.EUC_KR.rawValue))),
                                    bom: Data())

    static let all: [TextEncoding] = [
        .utf8, .utf8BOM,
        .utf16LE, .utf16LEBOM, .utf16BE, .utf16BEBOM,
        .latin1, .latin15, .windows1252, .windows1251, .windows1250,
        .macRoman, .shiftJIS, .eucJP, .gb18030, .big5, .eucKR, .ascii
    ]

    static func named(_ name: String) -> TextEncoding? {
        all.first { $0.name == name }
    }
}

enum EncodingSupport {
    struct DecodeResult {
        let text: String
        let encoding: TextEncoding
    }

    static func decode(_ data: Data) -> DecodeResult {
        if data.isEmpty {
            return DecodeResult(text: "", encoding: .utf8)
        }

        // BOM detection.
        if data.count >= 3, data[0] == 0xEF, data[1] == 0xBB, data[2] == 0xBF {
            let body = data.dropFirst(3)
            if let text = String(data: Data(body), encoding: .utf8) {
                return DecodeResult(text: text, encoding: .utf8BOM)
            }
        }
        if data.count >= 2, data[0] == 0xFF, data[1] == 0xFE {
            let body = data.dropFirst(2)
            if let text = String(data: Data(body), encoding: .utf16LittleEndian) {
                return DecodeResult(text: text, encoding: .utf16LEBOM)
            }
        }
        if data.count >= 2, data[0] == 0xFE, data[1] == 0xFF {
            let body = data.dropFirst(2)
            if let text = String(data: Data(body), encoding: .utf16BigEndian) {
                return DecodeResult(text: text, encoding: .utf16BEBOM)
            }
        }

        if let text = String(data: data, encoding: .utf8) {
            return DecodeResult(text: text, encoding: .utf8)
        }

        // UTF-16 without BOM: lots of zero bytes on one side.
        if data.count >= 4, data.count % 2 == 0 {
            var zeroEven = 0
            var zeroOdd = 0
            let sample = min(data.count, 4096)
            var i = 0
            while i + 1 < sample {
                if data[i] == 0 { zeroEven += 1 }
                if data[i + 1] == 0 { zeroOdd += 1 }
                i += 2
            }
            let pairs = sample / 2
            if pairs > 0 {
                if zeroOdd > pairs / 3 && zeroEven < pairs / 10,
                   let text = String(data: data, encoding: .utf16LittleEndian) {
                    return DecodeResult(text: text, encoding: .utf16LE)
                }
                if zeroEven > pairs / 3 && zeroOdd < pairs / 10,
                   let text = String(data: data, encoding: .utf16BigEndian) {
                    return DecodeResult(text: text, encoding: .utf16BE)
                }
            }
        }

        if let text = String(data: data, encoding: .windowsCP1252) {
            return DecodeResult(text: text, encoding: .windows1252)
        }
        if let text = String(data: data, encoding: .isoLatin1) {
            return DecodeResult(text: text, encoding: .latin1)
        }
        return DecodeResult(text: String(decoding: data, as: UTF8.self), encoding: .utf8)
    }

    static func decode(_ data: Data, as encoding: TextEncoding) -> String? {
        var body = data
        if !encoding.bom.isEmpty, body.starts(with: encoding.bom) {
            body = body.dropFirst(encoding.bom.count)
        }
        return String(data: body, encoding: encoding.encoding)
    }

    static func encode(_ text: String, as encoding: TextEncoding, lineEnding: LineEnding) -> Data? {
        let converted = text.replacingLineEndings(with: lineEnding)
        guard let body = converted.data(using: encoding.encoding) else { return nil }
        var data = Data()
        data.append(encoding.bom)
        data.append(body)
        return data
    }

    /// True when the data looks binary (NUL byte in the first few KB, no BOM).
    static func looksBinary(_ data: Data) -> Bool {
        let sample = data.prefix(8192)
        if sample.starts(with: [0xEF, 0xBB, 0xBF]) || sample.starts(with: [0xFF, 0xFE])
            || sample.starts(with: [0xFE, 0xFF]) {
            return false
        }
        return sample.contains(0)
    }
}
