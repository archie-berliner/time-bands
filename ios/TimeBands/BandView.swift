import SwiftUI

/// One place: an optional header row plus the scrolling band of hours.
/// Conforms to Animatable so the band glides when `instant` is changed inside withAnimation.
struct BandView: View, Animatable {
    let place: Place
    let isHome: Bool
    let homeTZ: TimeZone
    var instant: TimeInterval
    let minimal: Bool
    let showSky: Bool
    let showOffice: Bool
    let pointsPerHour: CGFloat
    let onTap: (CGFloat) -> Void   // tap position, in points from the centre line

    @Environment(\.colorScheme) private var scheme

    var animatableData: Double {
        get { instant }
        set { instant = newValue }
    }

    private var palette: Palette { Palette.of(scheme) }
    private var tz: TimeZone { place.timeZone }

    var body: some View {
        let local = LocalTime(tz, instant)
        let home = LocalTime(homeTZ, instant)

        VStack(alignment: .leading, spacing: 6) {
            if !minimal { header(local, home) }

            GeometryReader { geo in
                strip
                    .overlay {
                        if minimal { inlineLabels(local, home, width: geo.size.width) }
                    }
                    .contentShape(Rectangle())
                    .onTapGesture(coordinateSpace: .local) { location in
                        onTap(location.x - geo.size.width / 2)
                    }
            }
            .frame(height: minimal ? 76 : 58)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(place.label), \(local.timeString)")
    }

    // MARK: Header (regular layout)

    private func header(_ local: LocalTime, _ home: LocalTime) -> some View {
        HStack(alignment: .lastTextBaseline, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(place.label)
                        .font(.title3.weight(.semibold))
                        .lineLimit(1)
                    if isHome {
                        Text("HOME")
                            .font(.caption2.weight(.semibold))
                            .tracking(0.6)
                            .foregroundStyle(palette.accent)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .overlay(RoundedRectangle(cornerRadius: 4).stroke(palette.accent, lineWidth: 1))
                    }
                }
                Text(isHome ? Fmt.offset(local.offset)
                            : "\(Fmt.offset(local.offset)) · \(Fmt.diff(local.offset - home.offset))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 4) {
                Text(local.timeString)
                    .font(.system(size: 24, weight: .medium))
                    .monospacedDigit()
                HStack(spacing: 4) {
                    Text(Fmt.date(instant, tz: tz, template: "EEEdMMM"))
                    if local.dayNum != home.dayNum {
                        Text(Fmt.dayShift(local.dayNum - home.dayNum, short: false))
                            .foregroundStyle(palette.accent)
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: Band drawing

    private var strip: some View {
        let pal = palette
        let inst = instant
        let pph = Double(pointsPerHour)
        let office = place.office
        let tz = self.tz
        let mini = minimal
        let coords = place.coordinates
        let stops = pal.stops(place.color ?? .sky)
        let sky = showSky
        let showOffice = self.showOffice

        return Canvas { ctx, size in
            let w = size.width, h = size.height, cx = w / 2
            let secondsPerPoint = 3600 / pph
            let q: Double = 900
            let qw = CGFloat(q / secondsPerPoint)
            let t0 = inst - Double(cx) * secondsPerPoint - q
            let t1 = inst + Double(cx) * secondsPerPoint + q

            struct Mark { let x: CGFloat; let t: Double; let local: LocalTime; let light: Bool }
            var marks: [Mark] = []

            // Shading and office-hours strip, one quarter hour at a time
            var s = (t0 / q).rounded(.down) * q
            while s < t1 {
                let local = LocalTime(tz, s)
                let x = CGFloat((s - inst) / secondsPerPoint) + cx
                let shade = sky ? stops.shade(at: s + q / 2, lat: coords.lat, lon: coords.lon) : stops.flat
                ctx.fill(Path(CGRect(x: x.rounded(.down), y: 0, width: qw.rounded(.up) + 1, height: h)),
                         with: .color(shade.color))
                if showOffice, let office, office.contains(local) {
                    ctx.fill(Path(CGRect(x: x.rounded(.down), y: h - 6, width: qw.rounded(.up) + 1, height: 6)),
                             with: .color(pal.office))
                }
                marks.append(Mark(x: x, t: s, local: local, light: shade.isLight))
                s += q
            }

            // Hour ticks, hour numbers, midnight dates
            for m in marks {
                let ink: Color = m.light ? Color(red: 0.05, green: 0.06, blue: 0.1) : .white
                let x = m.x.rounded()
                if m.local.minute == 0 {
                    let midnight = m.local.hour == 0
                    ctx.fill(Path(CGRect(x: x, y: 0, width: midnight ? 2 : 1, height: midnight ? h : 10)),
                             with: .color(ink.opacity(midnight ? 0.9 : 0.45)))
                    let label = midnight
                        ? Fmt.date(m.t, tz: tz, template: "EEEd")
                        : String(format: "%02d", m.local.hour)
                    let text = Text(label)
                        .font(.system(size: 11, weight: midnight ? .semibold : .regular))
                        .monospacedDigit()
                        .foregroundColor(ink.opacity(midnight ? 0.95 : 0.8))
                    ctx.draw(text, at: CGPoint(x: x + 4, y: mini ? 6 : 13), anchor: .topLeading)
                } else if m.local.minute == 30 {
                    ctx.fill(Path(CGRect(x: x, y: 0, width: 1, height: 5)), with: .color(ink.opacity(0.3)))
                }
            }

            // The selected moment
            ctx.fill(Path(CGRect(x: cx.rounded() - 1, y: 0, width: 3, height: h)), with: .color(pal.accent))
        }
    }

    // MARK: Labels inside the band (minimal layout)

    private func inlineLabels(_ local: LocalTime, _ home: LocalTime, width: CGFloat) -> some View {
        let secondsPerPoint = 3600 / Double(pointsPerHour)
        let c = place.coordinates
        let stops = palette.stops(place.color ?? .sky)
        let shadeAt: (TimeInterval) -> RGB = { t in
            showSky ? stops.shade(at: t, lat: c.lat, lon: c.lon) : stops.flat
        }
        let nameLight = shadeAt(instant + Double(52 - width / 2) * secondsPerPoint).isLight
        let timeLight = shadeAt(instant + 50 * secondsPerPoint).isLight

        return HStack(alignment: .center, spacing: 0) {
            HStack(spacing: 6) {
                Text(place.label)
                    .font(.system(size: 17, weight: .semibold))
                    .lineLimit(1)
                if isHome {
                    Circle().fill(palette.accent).frame(width: 7, height: 7)
                }
            }
            .modifier(Ink(light: nameLight))
            .frame(maxWidth: max(0, width / 2 - 30), alignment: .leading)
            .padding(.leading, 12)
            .frame(width: width / 2, alignment: .leading)

            VStack(alignment: .leading, spacing: 1) {
                Text(local.timeString)
                    .font(.system(size: 24, weight: .medium))
                    .monospacedDigit()
                HStack(spacing: 4) {
                    Text(Fmt.date(instant, tz: tz, template: "EEEdMMM"))
                        .font(.system(size: 11))
                    if local.dayNum != home.dayNum {
                        Text(Fmt.dayShift(local.dayNum - home.dayNum, short: true))
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(palette.accent)
                    }
                }
            }
            .modifier(Ink(light: timeLight))
            .padding(.leading, 10)

            Spacer(minLength: 0)
        }
        .padding(.top, 10)
        .allowsHitTesting(false)
    }
}

/// Dark or light text with a soft halo, so labels stay readable over any shading.
private struct Ink: ViewModifier {
    let light: Bool

    func body(content: Content) -> some View {
        content
            .foregroundStyle(light ? Color(red: 0.05, green: 0.06, blue: 0.1) : Color.white)
            .shadow(color: light ? .white.opacity(0.7) : .black.opacity(0.55), radius: 3)
    }
}
