import SwiftUI

/// Whether someone in a place is likely reachable.
enum Presence: String {
    case inOffice, early, evening, weekend, awake, asleep

    var title: String {
        switch self {
        case .inOffice: return "In office"
        case .early: return "Early"
        case .evening: return "Evening"
        case .weekend: return "Weekend"
        case .awake: return "Awake"
        case .asleep: return "Asleep"
        }
    }

    var symbol: String {
        switch self {
        case .inOffice: return "briefcase.fill"
        case .early: return "sunrise.fill"
        case .evening: return "sunset.fill"
        case .weekend: return "cup.and.saucer.fill"
        case .awake: return "sun.max.fill"
        case .asleep: return "moon.fill"
        }
    }

    func tint(dark: Bool) -> Color {
        switch self {
        case .inOffice: return RGB(dark ? 0x5fd3a8 : 0x17805f).color
        case .early, .evening: return RGB(dark ? 0xf0a85a : 0xa2580c).color
        case .weekend, .awake: return RGB(dark ? 0x6cc4d9 : 0x1f6f85).color
        case .asleep: return RGB(dark ? 0x9aa3e0 : 0x3f4676).color
        }
    }
}

struct ReachStatus {
    let presence: Presence
    let detail: String   // "ends in 1h 30m", "office in 2h", "back Mon 09:00", "up at 07:00"
}

enum Reach {
    static func presence(_ place: Place, at t: TimeInterval, sleep: QuietHours) -> Presence {
        let local = LocalTime(place.timeZone, t)
        if let office = place.office {
            if office.contains(local) { return .inOffice }
            if sleep.contains(local.minuteOfDay) { return .asleep }
            if !(office.weekends || local.isWeekday) { return .weekend }
            return local.minuteOfDay < office.start ? .early : .evening
        }
        return sleep.contains(local.minuteOfDay) ? .asleep : .awake
    }

    /// The first quarter hour after `t`, up to 8 days ahead, where `test` holds.
    static func next(after t: TimeInterval, where test: (TimeInterval) -> Bool) -> TimeInterval? {
        var s = (t / 900).rounded(.down) * 900 + 900
        let limit = t + 8 * 86400
        while s < limit {
            if test(s) { return s }
            s += 900
        }
        return nil
    }

    static func status(_ place: Place, at t: TimeInterval, sleep: QuietHours) -> ReachStatus {
        let now = presence(place, at: t, sleep: sleep)
        let tz = place.timeZone
        let at: (TimeInterval) -> Presence = { presence(place, at: $0, sleep: sleep) }

        switch now {
        case .inOffice:
            if let end = next(after: t, where: { at($0) != .inOffice }) {
                return ReachStatus(presence: now, detail: "ends in " + Fmt.duration(end - t))
            }
        case .awake:
            if let bed = next(after: t, where: { at($0) == .asleep }) {
                return ReachStatus(presence: now, detail: "until " + LocalTime(tz, bed).timeString)
            }
        case .asleep where place.office == nil:
            if let up = next(after: t, where: { at($0) != .asleep }) {
                return ReachStatus(presence: now, detail: "up at " + LocalTime(tz, up).timeString)
            }
        default:
            if let open = next(after: t, where: { at($0) == .inOffice }) {
                if open - t <= 12 * 3600 {
                    return ReachStatus(presence: now, detail: "office in " + Fmt.duration(open - t))
                }
                let day = Fmt.date(open, tz: tz, template: "EEE")
                return ReachStatus(presence: now, detail: "back \(day) \(LocalTime(tz, open).timeString)")
            }
        }
        return ReachStatus(presence: now, detail: "")
    }
}

extension Fmt {
    /// "45m", "6h", "6h 30m", "2d 4h"
    static func duration(_ seconds: Double) -> String {
        let minutes = Int((max(0, seconds) / 60).rounded())
        let d = minutes / 1440, h = (minutes % 1440) / 60, m = minutes % 60
        if d > 0 { return h > 0 ? "\(d)d \(h)h" : "\(d)d" }
        if h > 0 { return m > 0 ? "\(h)h \(m)m" : "\(h)h" }
        return "\(m)m"
    }
}

/// Small rounded square with the presence icon.
struct PresenceChip: View {
    let presence: Presence
    var size: CGFloat = 22
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let tint = presence.tint(dark: scheme == .dark)
        RoundedRectangle(cornerRadius: size * 0.32, style: .continuous)
            .fill(tint.opacity(0.16))
            .frame(width: size, height: size)
            .overlay(
                Image(systemName: presence.symbol)
                    .font(.system(size: size * 0.5, weight: .semibold))
                    .foregroundStyle(tint)
            )
            .accessibilityLabel(presence.title)
    }
}
