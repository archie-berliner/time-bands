import SwiftUI

// MARK: - Add place

struct AddPlaceView: View {
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    struct Option: Identifiable {
        let id: String
        let tzID: String
        let label: String
        let detail: String
        var lat: Double? = nil
        var lon: Double? = nil
    }

    private static let all: [Option] = {
        // One entry per city name: iOS may list both Europe/Kiev and Europe/Kyiv.
        // Prefer the id that is already spelled like the city.
        var byLabel: [String: (option: Option, plain: Bool)] = [:]
        for id in TimeZone.knownTimeZoneIdentifiers {
            let label = Place.cityName(id)
            let plain = Place.rawCityName(id) == label
            if let previous = byLabel[label], previous.plain || !plain { continue }
            let region = id.contains("/")
                ? String(id.split(separator: "/")[0]).replacingOccurrences(of: "_", with: " ")
                : ""
            byLabel[label] = (Option(id: id, tzID: id, label: label, detail: region), plain)
        }
        var out = byLabel.values.map { $0.option }
        out.append(Option(id: "extra-UTC", tzID: "UTC", label: "UTC", detail: "Coordinated Universal Time"))
        for a in Locations.aliases where byLabel[a.name] == nil {
            out.append(Option(id: "alias-" + a.name, tzID: a.tzID, label: a.name,
                              detail: Place.cityName(a.tzID) + " time", lat: a.lat, lon: a.lon))
        }
        return out
    }()

    private var results: [Option] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        let list = q.isEmpty ? Self.all : Self.all.filter {
            $0.label.lowercased().contains(q) || $0.tzID.lowercased().contains(q)
        }
        return list.sorted { a, b in
            let pa = a.label.lowercased().hasPrefix(q), pb = b.label.lowercased().hasPrefix(q)
            return pa != pb ? pa : a.label < b.label
        }
    }

    var body: some View {
        NavigationStack {
            List(results) { option in
                Button {
                    store.add(option.tzID, label: option.label, lat: option.lat, lon: option.lon)
                    dismiss()
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(option.label).foregroundStyle(.primary)
                            if !option.detail.isEmpty {
                                Text(option.detail).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        Text(Fmt.offset(TimeZone(identifier: option.tzID)?.secondsFromGMT() ?? 0))
                            .font(.caption)
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .listStyle(.plain)
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "City or time zone")
            .navigationTitle("Add place")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }
}

// MARK: - Go to date

struct GoToDateView: View {
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    let start: TimeInterval
    let onGo: (TimeInterval) -> Void

    @State private var date = Date()
    @State private var placeID: UUID?

    private var place: Place { store.places.first { $0.id == placeID } ?? store.home }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Time in", selection: placeBinding) {
                        ForEach(store.places) { p in
                            Text(p.id == store.homeID ? "\(p.label) (home)" : p.label).tag(p.id)
                        }
                    }
                    DatePicker("Date", selection: $date, displayedComponents: .date)
                    DatePicker("Time", selection: $date, displayedComponents: .hourAndMinute)
                } footer: {
                    Text("In \(place.label)'s local time. All bands move to that moment.")
                }
            }
            .environment(\.timeZone, place.timeZone)
            .navigationTitle("Go to date")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Go") {
                        onGo(date.timeIntervalSince1970)
                        dismiss()
                    }
                }
            }
        }
        .onAppear {
            if placeID == nil {
                placeID = store.homeID
                date = Date(timeIntervalSince1970: start)
            }
        }
    }

    /// Changing the place keeps the date and time you picked, now read in that place's time zone.
    private var placeBinding: Binding<UUID> {
        Binding(
            get: { place.id },
            set: { newID in
                if let newTZ = store.places.first(where: { $0.id == newID })?.timeZone {
                    var from = Calendar(identifier: .gregorian)
                    from.timeZone = place.timeZone
                    var to = Calendar(identifier: .gregorian)
                    to.timeZone = newTZ
                    let parts = from.dateComponents([.year, .month, .day, .hour, .minute], from: date)
                    if let moved = to.date(from: parts) { date = moved }
                }
                placeID = newID
            }
        )
    }
}

// MARK: - Edit places (reorder, delete)

struct EditPlacesView: View {
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(store.places) { place in
                        HStack {
                            Text(place.label)
                            Spacer()
                            if place.id == store.homeID {
                                Image(systemName: "house.fill").foregroundStyle(.tint)
                            }
                        }
                    }
                    .onMove { store.move(from: $0, to: $1) }
                    .onDelete { store.delete(at: $0) }
                } footer: {
                    Text("Long-press a band on the main screen to change its name or colour, or make it home.")
                }
            }
            .environment(\.editMode, .constant(.active))
            .navigationTitle("Places")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

// MARK: - Default hours & sleep

struct OfficeHoursView: View {
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TimePicker(title: "Start", minutes: $store.defaultOffice.start)
                    TimePicker(title: "End", minutes: $store.defaultOffice.end)
                    Toggle("Include weekends", isOn: $store.defaultOffice.weekends)
                } header: {
                    Text("Default office hours")
                } footer: {
                    Text("Used when you switch on office hours for a place. Each place can then have its own hours in its band settings.")
                }

                Section {
                    TimePicker(title: "Bedtime", minutes: $store.sleep.start)
                    TimePicker(title: "Wake up", minutes: $store.sleep.end)
                } header: {
                    Text("Sleep hours")
                } footer: {
                    Text("Used by the “Can I reach them?” widget to show when people are probably asleep, in their local time.")
                }
            }
            .navigationTitle("Default hours")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

/// Picks a time of day in 15-minute steps, stored as minutes after midnight.
struct TimePicker: View {
    let title: String
    @Binding var minutes: Int

    private static let quarters = Array(stride(from: 0, through: 24 * 60 - 15, by: 15))

    var body: some View {
        Picker(title, selection: $minutes) {
            ForEach(Self.quarters, id: \.self) { m in
                Text(String(format: "%02d:%02d", m / 60, m % 60)).tag(m)
            }
        }
    }
}

// MARK: - Pinned times

struct PinsView: View {
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    let onSelect: (PinnedMoment) -> Void

    private var sorted: [PinnedMoment] { store.pins.sorted { $0.date < $1.date } }

    var body: some View {
        NavigationStack {
            List {
                if store.pins.isEmpty {
                    Text("Drag the bands to a time, then tap the pin button at the top to save it here. The next upcoming pinned time shows in the Pinned widget.")
                        .foregroundStyle(.secondary)
                }
                ForEach(sorted) { pin in
                    Button {
                        onSelect(pin)
                        dismiss()
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(pin.name)
                                .foregroundStyle(pin.date < Date() ? Color.secondary : Color.primary)
                            Text("\(Fmt.date(pin.date.timeIntervalSince1970, tz: store.home.timeZone, template: "EEEdMMMHHmm")) · \(store.home.label)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .onDelete { offsets in
                    let list = sorted
                    for i in offsets { store.removePin(list[i].id) }
                }
            }
            .navigationTitle("Pinned times")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

// MARK: - Band settings

struct BandSettingsView: View {
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    let placeID: UUID

    @State private var name = ""

    private var place: Place? { store.places.first { $0.id == placeID } }
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 12), count: 5)

    var body: some View {
        NavigationStack {
            Form {
                Section("Name") {
                    TextField("Name", text: $name)
                        .submitLabel(.done)
                        .onSubmit(saveName)
                }

                Section("Colour") {
                    LazyVGrid(columns: columns, spacing: 16) {
                        ForEach(BandColor.allCases) { color in
                            swatch(color)
                        }
                    }
                    .padding(.vertical, 8)
                }

                Section {
                    Toggle("Office hours", isOn: officeOn)
                    if place?.office != nil {
                        TimePicker(title: "Start", minutes: officeField(\.start))
                        TimePicker(title: "End", minutes: officeField(\.end))
                        Toggle("Include weekends", isOn: officeField(\.weekends))
                    }
                } header: {
                    Text("Office hours")
                } footer: {
                    Text("In \(place?.label ?? "this place")'s local time. Leave off for places where you don't work with anyone, like family. They show day and night only.")
                }

                Section {
                    Button("Make home", systemImage: "house") {
                        store.homeID = placeID
                    }
                    .disabled(store.homeID == placeID)

                    Button("Remove", systemImage: "trash", role: .destructive) {
                        if let place { store.remove(place) }
                        dismiss()
                    }
                    .disabled(store.places.count < 2)
                }
            }
            .navigationTitle(place?.label ?? "Band")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        saveName()
                        dismiss()
                    }
                }
            }
        }
        .onAppear { name = place?.label ?? "" }
        .onDisappear(perform: saveName)
    }

    private func swatch(_ color: BandColor) -> some View {
        let stops = Palette.of(scheme).stops(color)
        let selected = (place?.color ?? .sky) == color
        return Button {
            store.setColor(color, for: placeID)
        } label: {
            VStack(spacing: 6) {
                Circle()
                    .fill(LinearGradient(colors: [stops.night.color, stops.dawn.color, stops.day.color, stops.noon.color],
                                         startPoint: .bottomLeading, endPoint: .topTrailing))
                    .frame(width: 40, height: 40)
                    .overlay(Circle().stroke(Color.primary, lineWidth: selected ? 2.5 : 0).padding(-4))
                Text(color.name)
                    .font(.caption2)
                    .foregroundStyle(selected ? .primary : .secondary)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(color.name)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var officeOn: Binding<Bool> {
        Binding(
            get: { place?.office != nil },
            set: { store.setOffice($0 ? store.defaultOffice : nil, for: placeID) }
        )
    }

    private func officeField<T>(_ key: WritableKeyPath<OfficeHours, T>) -> Binding<T> {
        Binding(
            get: { (place?.office ?? store.defaultOffice)[keyPath: key] },
            set: { value in
                var hours = place?.office ?? store.defaultOffice
                hours[keyPath: key] = value
                store.setOffice(hours, for: placeID)
            }
        )
    }

    private func saveName() {
        guard let place, name != place.label else { return }
        store.rename(place, to: name)
    }
}
