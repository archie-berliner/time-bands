import SwiftUI
import Combine
import WidgetKit

/// The user's places and settings. Saved to the shared App Group so the widgets see changes.
@MainActor
final class Store: ObservableObject {
    @Published var places: [Place] { didSet { save() } }
    @Published var homeID: UUID { didSet { save() } }
    @Published var defaultOffice: OfficeHours { didSet { save() } }
    @Published var minimal: Bool { didSet { save() } }
    @Published var showSky: Bool { didSet { save() } }
    @Published var showOffice: Bool { didSet { save() } }
    @Published var sleep: QuietHours { didSet { save() } }
    @Published var pins: [PinnedMoment] { didSet { save() } }

    init() {
        var s = SavedState.load() ?? SavedState.initial()
        for i in s.places.indices {
            if let fixed = Place.spelling[s.places[i].label] { s.places[i].label = fixed }
        }
        if s.perPlaceOffice != true {
            // Older versions had one set of office hours for every place.
            // Carry them over to each place; you can then switch them off for family and friends.
            // The old untouched default (9–17) becomes the new default, 9–18.
            if s.office == OfficeHours(start: 9 * 60, end: 17 * 60, weekends: false) {
                s.office = OfficeHours()
            }
            if s.showOffice != false {
                for i in s.places.indices { s.places[i].office = s.office }
            }
        }
        places = s.places
        homeID = s.homeID
        defaultOffice = s.office
        minimal = s.minimal
        showSky = s.showSky ?? true
        showOffice = s.showOffice ?? true
        sleep = s.sleep ?? QuietHours()
        pins = s.pins ?? []
        save()
    }

    var home: Place { places.first { $0.id == homeID } ?? places[0] }

    // MARK: Places

    func add(_ tzID: String, label: String, lat: Double? = nil, lon: Double? = nil) {
        places.append(Place(tzID: tzID, label: label, lat: lat, lon: lon))
    }

    func remove(_ place: Place) {
        guard places.count > 1 else { return }
        places.removeAll { $0.id == place.id }
        fixHome()
    }

    func rename(_ place: Place, to name: String) {
        guard let i = places.firstIndex(where: { $0.id == place.id }) else { return }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        places[i].label = trimmed.isEmpty ? Place.cityName(place.tzID) : trimmed
    }

    func setColor(_ color: BandColor, for id: UUID) {
        guard let i = places.firstIndex(where: { $0.id == id }) else { return }
        places[i].color = color == .sky ? nil : color
    }

    func setOffice(_ hours: OfficeHours?, for id: UUID) {
        guard let i = places.firstIndex(where: { $0.id == id }) else { return }
        places[i].office = hours
    }

    func move(from source: IndexSet, to destination: Int) {
        places.move(fromOffsets: source, toOffset: destination)
    }

    func delete(at offsets: IndexSet) {
        guard places.count - offsets.count >= 1 else { return }
        places.remove(atOffsets: offsets)
        fixHome()
    }

    private func fixHome() {
        if !places.contains(where: { $0.id == homeID }) { homeID = places[0].id }
    }

    // MARK: Pinned moments

    func addPin(name: String, at t: TimeInterval) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        pins.append(PinnedMoment(name: trimmed.isEmpty ? "Pinned time" : trimmed,
                                 date: Date(timeIntervalSince1970: t)))
    }

    func removePin(_ id: UUID) {
        pins.removeAll { $0.id == id }
    }

    // MARK: Saving

    private func save() {
        let state = SavedState(places: places, homeID: homeID, office: defaultOffice, minimal: minimal,
                               showSky: showSky, showOffice: showOffice, sleep: sleep, pins: pins,
                               perPlaceOffice: true)
        state.save()
        WidgetCenter.shared.reloadAllTimelines()
    }

    nonisolated static func cityName(_ tzID: String) -> String { Place.cityName(tzID) }
}
