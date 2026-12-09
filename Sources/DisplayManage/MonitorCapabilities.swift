import Foundation

/// Parsed MCCS capabilities: which VCP codes a monitor supports and, for discrete ones, which values.
struct MonitorCapabilities {
    /// VCP code -> allowed values (empty for continuous controls like sharpness).
    let vcp: [UInt8: [UInt8]]

    func supports(_ code: VCP) -> Bool { vcp[code.rawValue] != nil }
    func values(_ code: VCP) -> [UInt8] { vcp[code.rawValue] ?? [] }

    /// Parses the `vcp(...)` section of a capabilities string, e.g. `vcp(10 12 14(05 08) 60(0F 11))`.
    init(string: String) {
        var result: [UInt8: [UInt8]] = [:]
        guard let start = string.range(of: "vcp(") else { vcp = [:]; return }
        var i = start.upperBound
        var depth = 1
        var current: UInt8?
        var token = ""

        func flushToken(into list: inout [UInt8]?) {
            guard !token.isEmpty, let v = UInt8(token, radix: 16) else { token = ""; return }
            if list != nil { list!.append(v) } else { current = v; result[v] = [] }
            token = ""
        }

        var nested: [UInt8]?
        while i < string.endIndex, depth > 0 {
            let c = string[i]
            switch c {
            case "(":
                flushToken(into: &nested)
                depth += 1
                if depth == 2 { nested = [] }
            case ")":
                flushToken(into: &nested)
                if depth == 2, let code = current, let values = nested { result[code] = values; nested = nil }
                depth -= 1
            case " ":
                flushToken(into: &nested)
            default:
                if c.isHexDigit { token.append(c) }
            }
            i = string.index(after: i)
        }
        vcp = result
    }
}

/// Human-readable names for MCCS values (localized).
enum VCPNames {
    static func colorPreset(_ v: UInt8) -> String {
        switch v {
        case 0x01: return "sRGB"
        case 0x02: return String(localized: "Nativ")
        case 0x03: return "4000 K"
        case 0x04: return "5000 K"
        case 0x05: return "6500 K"
        case 0x06: return "7500 K"
        case 0x07: return "8200 K"
        case 0x08: return "9300 K"
        case 0x09: return "10000 K"
        case 0x0A: return "11500 K"
        case 0x0B: return String(localized: "Benutzer 1")
        case 0x0C: return String(localized: "Benutzer 2")
        case 0x0D: return String(localized: "Benutzer 3")
        default: return String(format: "0x%02X", v)
        }
    }

    static func input(_ v: UInt8) -> String {
        switch v {
        case 0x01: return "VGA 1"
        case 0x02: return "VGA 2"
        case 0x03: return "DVI 1"
        case 0x04: return "DVI 2"
        case 0x0F: return "DisplayPort 1"
        case 0x10: return "DisplayPort 2"
        case 0x11: return "HDMI 1"
        case 0x12: return "HDMI 2"
        case 0x1B: return "USB-C"
        default: return String(format: "0x%02X", v)
        }
    }

    static func displayMode(_ v: UInt8) -> String {
        switch v {
        case 0x00: return String(localized: "mode.standard", defaultValue: "Standard")
        case 0x01: return String(localized: "Produktivität")
        case 0x02: return String(localized: "Gemischt")
        case 0x03: return String(localized: "Film")
        case 0x04: return String(localized: "Benutzerdefiniert")
        case 0x05: return String(localized: "Spiele")
        case 0x06: return String(localized: "Sport")
        default: return String(format: "0x%02X", v)
        }
    }
}
