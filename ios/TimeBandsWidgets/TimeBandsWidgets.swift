import WidgetKit
import SwiftUI
import UIKit
import AppIntents

@main
struct TimeBandsWidgets: WidgetBundle {
    var body: some Widget {
        ReachWidget()
        PinnedWidget()
    }
}

// MARK: - Shared helpers

private func loadState() -> SavedState { SavedState.load() ?? SavedState.initial() }

/// Places other than home, in the app's order (all places if home is the only one).
private func others(_ state: SavedState) -> [Place] {
    let list = state.places.filter { $0.id != state.homeID }
    return list.isEmpty ? state.places : list
}

/// "NY", "SF", "TOK"
private func code(_ label: String) -> String {
    let words = label.split(separator: " ")
    if words.count > 1 { return words.prefix(3).compactMap { $0.first }.map(String.init).joined().uppercased() }
    return String(label.prefix(3)).uppercased()
}

private func dayShift(_ place: Place, _ home: Place, _ t: TimeInterval) -> String {
    let d = LocalTime(place.timeZone, t).dayNum - LocalTime(home.timeZone, t).dayNum
    return d == 0 ? "" : Fmt.dayShift(d, short: true)
}

/// 24 hours of one place's day: daylight shading, office hours and a "now" mark.
struct DayStrip: View {
    let place: Place
    let at: TimeInterval
    let showOffice: Bool
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let pal = Palette.of(scheme)
        let stops = pal.stops(place.color ?? .sky)
        let c = place.coordinates
        let tz = place.timeZone
        let local = LocalTime(tz, at)
        let midnight = at - Double(local.hour * 3600 + local.minute * 60)
        Canvas { ctx, size in
            let w = size.width, h = size.height, qw = w / 96
            for q in 0..<96 {
                let t = midnight + Double(q) * 900
                let x = CGFloat(q) * qw
                ctx.fill(Path(CGRect(x: x, y: 0, width: qw + 0.5, height: h)),
                         with: .color(stops.shade(at: t + 450, lat: c.lat, lon: c.lon).color))
                if showOffice, let office = place.office, office.contains(LocalTime(tz, t)) {
                    ctx.fill(Path(CGRect(x: x, y: h - 2.5, width: qw + 0.5, height: 2.5)), with: .color(pal.office))
                }
            }
            let nx = w * CGFloat(local.minuteOfDay) / 1440
            ctx.fill(Path(CGRect(x: nx - 1, y: 0, width: 2, height: h)), with: .color(pal.accent))
        }
        .clipShape(Capsule())
    }
}

// MARK: - "Can I reach them?" widget

struct PlaceEntity: AppEntity {
    let id: String
    let name: String

    static var typeDisplayRepresentation: TypeDisplayRepresentation { "Place" }
    static var defaultQuery: PlaceQuery { PlaceQuery() }
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }
}

struct PlaceQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [PlaceEntity] {
        all().filter { identifiers.contains($0.id) }
    }

    func suggestedEntities() async throws -> [PlaceEntity] { all() }

    private func all() -> [PlaceEntity] {
        loadState().places.map { PlaceEntity(id: $0.id.uuidString, name: $0.label) }
    }
}

struct ReachConfig: WidgetConfigurationIntent {
    static var title: LocalizedStringResource { "Can I reach them?" }
    static var description: IntentDescription { IntentDescription("Choose the place to show first.") }

    @Parameter(title: "Show first")
    var place: PlaceEntity?

    init() {}
}

struct ReachEntry: TimelineEntry {
    let date: Date
    let state: SavedState
    let focus: String?

    var home: Place { state.home }
    var sleep: QuietHours { state.sleep ?? QuietHours() }

    var ordered: [Place] {
        var list = others(state)
        if let focus, let p = state.places.first(where: { $0.id.uuidString == focus }) {
            list.removeAll { $0.id == p.id }
            list.insert(p, at: 0)
        }
        return list
    }
}

struct ReachProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> ReachEntry {
        ReachEntry(date: .now, state: SavedState.initial(), focus: nil)
    }

    func snapshot(for configuration: ReachConfig, in context: Context) async -> ReachEntry {
        ReachEntry(date: .now, state: loadState(), focus: configuration.place?.id)
    }

    func timeline(for configuration: ReachConfig, in context: Context) async -> Timeline<ReachEntry> {
        let state = loadState()
        let focus = configuration.place?.id
        let start = (Date().timeIntervalSince1970 / 900).rounded(.down) * 900
        var entries = [ReachEntry(date: .now, state: state, focus: focus)]
        for i in 1...24 {   // every 15 minutes for the next 6 hours
            entries.append(ReachEntry(date: Date(timeIntervalSince1970: start + Double(i) * 900), state: state, focus: focus))
        }
        return Timeline(entries: entries, policy: .atEnd)
    }
}

struct ReachWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "Reach", intent: ReachConfig.self, provider: ReachProvider()) { entry in
            ReachView(entry: entry)
        }
        .configurationDisplayName("Can I reach them?")
        .description("Office hours, awake or asleep, and when that changes.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular])
    }
}

struct ReachView: View {
    let entry: ReachEntry
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var scheme

    private var t: TimeInterval { entry.date.timeIntervalSince1970 }

    var body: some View {
        Group {
            switch family {
            case .systemSmall: small
            case .accessoryRectangular: rectangular
            default: medium
            }
        }
        .containerBackground(for: .widget) {
            Color(uiColor: .systemBackground).opacity(family == .accessoryRectangular ? 0 : 1)
        }
    }

    private var small: some View {
        let place = entry.ordered.first ?? entry.home
        let status = Reach.status(place, at: t, sleep: entry.sleep)
        let tint = status.presence.tint(dark: scheme == .dark)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 4) {
                Text(place.label).font(.footnote.weight(.semibold)).lineLimit(1)
                Spacer(minLength: 2)
                Image(systemName: status.presence.symbol)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(tint)
            }
            Spacer(minLength: 0)
            Text(LocalTime(place.timeZone, t).timeString)
                .font(.system(size: 34, weight: .medium))
                .monospacedDigit()
                .minimumScaleFactor(0.7)
            Text(status.presence.title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(tint)
            Text(status.detail)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Spacer(minLength: 6)
            DayStrip(place: place, at: t, showOffice: entry.state.showOffice ?? true)
                .frame(height: 8)
        }
    }

    private var medium: some View {
        let home = entry.home
        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text("Can I reach them?").font(.caption.weight(.semibold))
                Spacer()
                Text("\(Fmt.date(t, tz: home.timeZone, template: "EEE")) \(LocalTime(home.timeZone, t).timeString) \(home.label)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            VStack(spacing: 0) {
                ForEach(Array(entry.ordered.prefix(4))) { place in
                    reachRow(place)
                        .frame(maxHeight: .infinity)
                }
            }
        }
    }

    private func reachRow(_ place: Place) -> some View {
        let status = Reach.status(place, at: t, sleep: entry.sleep)
        return HStack(spacing: 9) {
            PresenceChip(presence: status.presence, size: 22)
            VStack(alignment: .leading, spacing: 0) {
                Text(place.label).font(.footnote.weight(.semibold)).lineLimit(1)
                statusLine(status)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            Text(LocalTime(place.timeZone, t).timeString)
                .font(.system(size: 15, weight: .medium))
                .monospacedDigit()
        }
    }

    private func statusLine(_ status: ReachStatus) -> Text {
        if status.detail.isEmpty { return Text(status.presence.title) }
        let detail = Text(status.detail).fontWeight(.semibold).foregroundStyle(.primary)
        return Text("\(status.presence.title) · \(detail)")
    }

    private var rectangular: some View {
        VStack(alignment: .leading, spacing: 1) {
            ForEach(Array(entry.ordered.prefix(3))) { place in
                let status = Reach.status(place, at: t, sleep: entry.sleep)
                HStack(spacing: 4) {
                    Image(systemName: status.presence.symbol)
                        .font(.caption2)
                        .frame(width: 13)
                    Text(place.label).font(.caption.weight(.semibold)).lineLimit(1)
                    Spacer(minLength: 2)
                    Text(status.detail.isEmpty ? status.presence.title : status.detail)
                        .font(.caption2)
                        .lineLimit(1)
                }
                .opacity(status.presence == .asleep ? 0.6 : 1)
            }
        }
    }
}

// MARK: - Pinned moment widget

struct PinnedEntry: TimelineEntry {
    let date: Date
    let state: SavedState
    let pin: PinnedMoment?
}

struct PinnedProvider: TimelineProvider {
    func placeholder(in context: Context) -> PinnedEntry {
        PinnedEntry(date: .now, state: SavedState.initial(),
                    pin: PinnedMoment(name: "Team call", date: .now.addingTimeInterval(4 * 86400)))
    }

    func getSnapshot(in context: Context, completion: @escaping (PinnedEntry) -> Void) {
        completion(make())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<PinnedEntry>) -> Void) {
        let entry = make()
        // Refresh after the pinned time passes (to move on to the next one), and every few hours anyway.
        let soon = Date().addingTimeInterval(3 * 3600)
        let refresh = min(entry.pin.map { $0.date.addingTimeInterval(60) } ?? soon, soon)
        completion(Timeline(entries: [entry], policy: .after(refresh)))
    }

    private func make() -> PinnedEntry {
        let state = loadState()
        let now = Date()
        let next = (state.pins ?? []).filter { $0.date > now }.min { $0.date < $1.date }
        return PinnedEntry(date: now, state: state, pin: next)
    }
}

struct PinnedWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "Pinned", provider: PinnedProvider()) { entry in
            PinnedView(entry: entry)
        }
        .configurationDisplayName("Pinned time")
        .description("Your next pinned time in every place, with a countdown.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryInline])
    }
}

struct PinnedView: View {
    let entry: PinnedEntry
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var scheme

    private var accent: Color { Palette.of(scheme).accent }

    var body: some View {
        Group {
            if let pin = entry.pin {
                switch family {
                case .systemSmall: small(pin)
                case .accessoryRectangular: rectangular(pin)
                case .accessoryInline: Text("\(pin.name) in \(pin.date, style: .relative)")
                default: medium(pin)
                }
            } else {
                empty
            }
        }
        .containerBackground(for: .widget) {
            Color(uiColor: .systemBackground).opacity(family == .systemSmall || family == .systemMedium ? 1 : 0)
        }
    }

    private func whenLine(_ pin: PinnedMoment, withDate: Bool) -> String {
        let home = entry.state.home
        let t = pin.date.timeIntervalSince1970
        let time = LocalTime(home.timeZone, t).timeString
        let day = Fmt.date(t, tz: home.timeZone, template: withDate ? "EEEdMMM" : "EEE")
        return "\(day) · \(time) \(home.label)"
    }

    private var empty: some View {
        VStack(alignment: .leading, spacing: 4) {
            Image(systemName: "pin").foregroundStyle(accent)
            Text("No pinned time").font(.footnote.weight(.semibold))
            if family == .systemSmall || family == .systemMedium {
                Text("In the app, drag to a time and tap the pin button.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private func small(_ pin: PinnedMoment) -> some View {
        let t = pin.date.timeIntervalSince1970
        return VStack(alignment: .leading, spacing: 1) {
            Text(pin.name).font(.footnote.weight(.semibold)).lineLimit(1)
            Text(whenLine(pin, withDate: false)).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
            Text("in \(pin.date, style: .relative)")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(accent)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
                .padding(.top, 3)
            Spacer(minLength: 4)
            ForEach(Array(others(entry.state).prefix(2))) { place in
                HStack(spacing: 6) {
                    skyChip(place, t, width: 16, height: 11)
                    Text(place.label).font(.caption.weight(.semibold)).lineLimit(1)
                    Spacer(minLength: 2)
                    Text(LocalTime(place.timeZone, t).timeString).font(.footnote.weight(.medium)).monospacedDigit()
                }
            }
        }
    }

    private func medium(_ pin: PinnedMoment) -> some View {
        let t = pin.date.timeIntervalSince1970
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Label("PINNED", systemImage: "pin.fill")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(accent)
                Text(pin.name).font(.subheadline.weight(.semibold)).lineLimit(2)
                Text(whenLine(pin, withDate: true)).font(.caption2).foregroundStyle(.secondary).lineLimit(2)
                Spacer(minLength: 0)
                Text("starts in").font(.caption2).foregroundStyle(.secondary)
                Text(pin.date, style: .relative)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(accent)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
            }
            .frame(width: 112, alignment: .leading)

            Divider()

            VStack(spacing: 0) {
                ForEach(Array(others(entry.state).prefix(4))) { place in
                    pinnedRow(place, t)
                        .frame(maxHeight: .infinity)
                }
            }
        }
    }

    private func pinnedRow(_ place: Place, _ t: TimeInterval) -> some View {
        let status = Reach.status(place, at: t, sleep: entry.state.sleep ?? QuietHours())
        let shift = dayShift(place, entry.state.home, t)
        return HStack(spacing: 8) {
            skyChip(place, t, width: 22, height: 14)
            VStack(alignment: .leading, spacing: 0) {
                Text(place.label).font(.caption.weight(.semibold)).lineLimit(1)
                Text(status.presence.title)
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(status.presence.tint(dark: scheme == .dark))
            }
            Spacer(minLength: 2)
            Text(LocalTime(place.timeZone, t).timeString)
                .font(.system(size: 15, weight: .medium))
                .monospacedDigit()
            Text(shift)
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(accent)
                .frame(width: 20, alignment: .leading)
        }
    }

    private func rectangular(_ pin: PinnedMoment) -> some View {
        let t = pin.date.timeIntervalSince1970
        let line = others(entry.state).prefix(3)
            .map { "\(code($0.label)) \(LocalTime($0.timeZone, t).timeString)" }
            .joined(separator: "  ")
        return VStack(alignment: .leading, spacing: 1) {
            Text(pin.name).font(.headline).lineLimit(1)
            Text(line).font(.caption.weight(.semibold)).monospacedDigit().lineLimit(1)
            Text("in \(pin.date, style: .relative)").font(.caption2).lineLimit(1)
        }
    }

    /// The sky colour at that moment in that place.
    private func skyChip(_ place: Place, _ t: TimeInterval, width: CGFloat, height: CGFloat) -> some View {
        let c = place.coordinates
        let shade = Palette.of(scheme).stops(place.color ?? .sky).shade(at: t, lat: c.lat, lon: c.lon)
        return RoundedRectangle(cornerRadius: height * 0.3, style: .continuous)
            .fill(shade.color)
            .overlay(RoundedRectangle(cornerRadius: height * 0.3, style: .continuous).stroke(.primary.opacity(0.08), lineWidth: 1))
            .frame(width: width, height: height)
    }
}
