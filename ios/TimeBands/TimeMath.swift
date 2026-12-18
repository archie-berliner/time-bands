import SwiftUI

/// Wall-clock time in one time zone at one instant.
struct LocalTime {
    let offset: Int      // seconds from UTC
    let hour: Int
    let minute: Int
    let weekday: Int     // 0 = Sunday
    let dayNum: Int      // days since 1 Jan 1970, local

    init(_ tz: TimeZone, _ t: TimeInterval) {
        let off = tz.secondsFromGMT(for: Date(timeIntervalSince1970: t))
        let localSeconds = t + Double(off)
        let dn = Int((localSeconds / 86400).rounded(.down))
        let secondOfDay = Int((localSeconds - Double(dn) * 86400).rounded(.down))
        offset = off
        dayNum = dn
        hour = min(23, secondOfDay / 3600)
        minute = (secondOfDay % 3600) / 60
        weekday = ((dn + 4) % 7 + 7) % 7   // 1 Jan 1970 was a Thursday
    }

    var minuteOfDay: Int { hour * 60 + minute }
    var quarter: Int { hour * 4 + minute / 15 }
    var timeString: String { String(format: "%02d:%02d", hour, minute) }
    var isWeekday: Bool { (1...5).contains(weekday) }
}

enum Fmt {
    nonisolated(unsafe) private static var cache: [String: DateFormatter] = [:]

    static func date(_ t: TimeInterval, tz: TimeZone, template: String) -> String {
        let key = tz.identifier + "|" + template
        let formatter: DateFormatter
        if let cached = cache[key] {
            formatter = cached
        } else {
            formatter = DateFormatter()
            formatter.timeZone = tz
            formatter.locale = .current
            formatter.setLocalizedDateFormatFromTemplate(template)
            cache[key] = formatter
        }
        return formatter.string(from: Date(timeIntervalSince1970: t))
    }

    static func offset(_ seconds: Int) -> String {
        let sign = seconds < 0 ? "−" : "+"
        let minutes = abs(seconds) / 60
        let tail = minutes % 60 != 0 ? String(format: ":%02d", minutes % 60) : ""
        return "UTC" + sign + "\(minutes / 60)" + tail
    }

    static func diff(_ seconds: Int) -> String {
        if seconds == 0 { return "same as home" }
        let minutes = abs(seconds) / 60
        var parts: [String] = []
        if minutes / 60 > 0 { parts.append("\(minutes / 60)h") }
        if minutes % 60 > 0 { parts.append("\(minutes % 60)m") }
        return parts.joined(separator: " ") + (seconds > 0 ? " ahead" : " behind")
    }

    static func span(_ seconds: Double) -> String {
        let minutes = Int((abs(seconds) / 60).rounded())
        let d = minutes / 1440, h = (minutes % 1440) / 60, m = minutes % 60
        var parts: [String] = []
        if d > 0 { parts.append("\(d)d") }
        if h > 0 { parts.append("\(h)h") }
        if m > 0 || parts.isEmpty { parts.append("\(m)m") }
        return (seconds < 0 ? "−" : "+") + parts.joined(separator: " ") + " from now"
    }

    static func dayShift(_ days: Int, short: Bool) -> String {
        let sign = days > 0 ? "+" : "−"
        let n = abs(days)
        return sign + "\(n)" + (short ? "d" : (n == 1 ? " day" : " days"))
    }
}

struct RGB {
    let r: Double, g: Double, b: Double

    init(r: Double, g: Double, b: Double) { self.r = r; self.g = g; self.b = b }

    init(_ hex: UInt32) {
        r = Double((hex >> 16) & 0xff) / 255
        g = Double((hex >> 8) & 0xff) / 255
        b = Double(hex & 0xff) / 255
    }

    var color: Color { Color(red: r, green: g, blue: b) }
    var isLight: Bool { 0.2126 * r + 0.7152 * g + 0.0722 * b > 0.55 }

    func mix(_ other: RGB, _ f: Double) -> RGB {
        RGB(r: r + (other.r - r) * f, g: g + (other.g - g) * f, b: b + (other.b - b) * f)
    }
    /// Hue, saturation and brightness, each 0…1.
    static func hsb(_ h: Double, _ s: Double, _ v: Double) -> RGB {
        let h6 = (h - h.rounded(.down)) * 6
        let i = Int(h6.rounded(.down)) % 6
        let f = h6 - h6.rounded(.down)
        let p = v * (1 - s), q = v * (1 - f * s), t = v * (1 - (1 - f) * s)
        switch i {
        case 0: return RGB(r: v, g: t, b: p)
        case 1: return RGB(r: q, g: v, b: p)
        case 2: return RGB(r: p, g: v, b: t)
        case 3: return RGB(r: p, g: q, b: v)
        case 4: return RGB(r: t, g: p, b: v)
        default: return RGB(r: v, g: p, b: q)
        }
    }
}

enum Sun {
    /// Sun elevation in degrees at an instant and place, and whether it is still rising.
    /// Low-precision solar position; accurate to well under a degree, plenty for shading.
    static func position(_ t: TimeInterval, lat: Double, lon: Double) -> (elevation: Double, rising: Bool) {
        let rad = Double.pi / 180
        let d = t / 86400 - 10957.5                       // days since J2000
        let g = (357.529 + 0.98560028 * d) * rad
        let l = (280.459 + 0.98564736 * d + 1.915 * sin(g) + 0.020 * sin(2 * g)) * rad
        let e = (23.439 - 0.00000036 * d) * rad
        let ra = atan2(cos(e) * sin(l), cos(l))
        let dec = asin(sin(e) * sin(l))
        let gmst = (18.697374558 + 24.06570982441908 * d) * 15
        let tau = 2 * Double.pi
        var ha = ((gmst + lon) * rad - ra).truncatingRemainder(dividingBy: tau)
        if ha > .pi { ha -= tau }
        if ha < -.pi { ha += tau }
        let la = lat * rad
        let el = asin(max(-1, min(1, sin(la) * sin(dec) + cos(la) * cos(dec) * cos(ha)))) / rad
        return (el, ha < 0)
    }
}

/// Colour choices for a band. "Sky" is the default blue-to-night palette.
enum BandColor: String, Codable, CaseIterable, Identifiable {
    case sky, red, orange, yellow, green, teal, blue, purple, pink, graphite

    var id: String { rawValue }
    var name: String { rawValue.capitalized }

    fileprivate var hue: Double? {
        switch self {
        case .sky: return nil
        case .red: return 0.0
        case .orange: return 0.075
        case .yellow: return 0.14
        case .green: return 0.36
        case .teal: return 0.48
        case .blue: return 0.6
        case .purple: return 0.75
        case .pink: return 0.9
        case .graphite: return 0.6
        }
    }
    fileprivate var saturation: Double { self == .graphite ? 0.08 : 1 }
}

/// The six key colours a band moves through over a day.
struct SkyStops {
    let night: RGB, eve: RGB, dawn: RGB, dusk: RGB, day: RGB, noon: RGB

    /// Colour used when daylight shading is off.
    var flat: RGB { day }

    /// Shade for a sun elevation: night below −12°, twilight up to the horizon,
    /// low sun, full daylight from 10°, palest from 45°.
    func shade(elevation: Double, rising: Bool) -> RGB {
        let tw = rising ? dawn : dusk
        let stops: [(Double, RGB)] = [(-91, night), (-12, night), (-6, eve), (-1, tw), (2, tw), (10, day), (45, noon), (91, noon)]
        var i = 0
        while i < stops.count - 2 && stops[i + 1].0 < elevation { i += 1 }
        let (e0, a) = stops[i]
        let (e1, b) = stops[i + 1]
        return a.mix(b, max(0, min(1, (elevation - e0) / (e1 - e0))))
    }

    func shade(at t: TimeInterval, lat: Double, lon: Double) -> RGB {
        let sun = Sun.position(t, lat: lat, lon: lon)
        return shade(elevation: sun.elevation, rising: sun.rising)
    }
}

/// Band colours and the two accent colours, for light and dark mode.
struct Palette {
    let sky: SkyStops
    let accent: Color
    let office: Color
    let isDark: Bool

    static let light = Palette(dark: false)
    static let dark = Palette(dark: true)
    static func of(_ scheme: ColorScheme) -> Palette { scheme == .dark ? dark : light }

    private init(dark: Bool) {
        isDark = dark
        sky = SkyStops(
            night: RGB(dark ? 0x0a0f1e : 0x1d2640),
            eve:   RGB(dark ? 0x232a4e : 0x3f4676),
            dawn:  RGB(dark ? 0x8a5966 : 0xe6a79f),
            dusk:  RGB(dark ? 0x946444 : 0xeda97a),
            day:   RGB(dark ? 0x4b6c8c : 0xb6d3ee),
            noon:  RGB(dark ? 0x6286a8 : 0xdbecf9)
        )
        accent = RGB(dark ? 0xff8a4c : 0xd4500f).color
        office = RGB(dark ? 0x5fd3a8 : 0x17805f).color
    }

    /// Night-to-noon colours for a band colour: darkest at night, palest at midday.
    func stops(_ c: BandColor) -> SkyStops {
        guard let h = c.hue else { return sky }
        let s = c.saturation
        if isDark {
            return SkyStops(night: .hsb(h, 0.55 * s, 0.13), eve: .hsb(h, 0.5 * s, 0.22),
                            dawn: .hsb(h, 0.45 * s, 0.42), dusk: .hsb(h, 0.45 * s, 0.42),
                            day: .hsb(h, 0.4 * s, 0.52), noon: .hsb(h, 0.32 * s, 0.62))
        }
        return SkyStops(night: .hsb(h, 0.6 * s, 0.27), eve: .hsb(h, 0.5 * s, 0.42),
                        dawn: .hsb(h, 0.42 * s, 0.72), dusk: .hsb(h, 0.42 * s, 0.72),
                        day: .hsb(h, 0.26 * s, 0.88), noon: .hsb(h, 0.13 * s, 0.97))
    }
}
