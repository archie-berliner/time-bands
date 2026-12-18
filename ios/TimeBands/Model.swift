import Foundation

/// Shared storage so the widgets can read the app's places and settings.
/// The id must match the App Group you add in Xcode for BOTH the app and the widget extension
/// (target → Signing & Capabilities → + Capability → App Groups).
enum AppGroup {
    static let id = "group.com.example.timebands"
    static var defaults: UserDefaults { UserDefaults(suiteName: id) ?? .standard }
}

struct OfficeHours: Codable, Equatable, Hashable {
    var start = 9 * 60   // minutes after midnight, local time
    var end = 18 * 60
    var weekends = false

    func contains(_ local: LocalTime) -> Bool {
        (weekends || local.isWeekday) && start < end
            && local.minuteOfDay >= start && local.minuteOfDay < end
    }
}

/// When people are probably asleep. Wraps past midnight (23:00–07:00 by default).
struct QuietHours: Codable, Equatable, Hashable {
    var start = 23 * 60
    var end = 7 * 60

    func contains(_ minuteOfDay: Int) -> Bool {
        if start == end { return false }
        return start > end
            ? (minuteOfDay >= start || minuteOfDay < end)
            : (minuteOfDay >= start && minuteOfDay < end)
    }
}

struct Place: Identifiable, Codable, Hashable {
    var id = UUID()
    var tzID: String
    var label: String
    var lat: Double? = nil   // set when the place was added as a named city
    var lon: Double? = nil
    var color: BandColor? = nil      // nil = the default sky colours
    var office: OfficeHours? = nil   // nil = no office hours for this place (e.g. family)

    var timeZone: TimeZone { TimeZone(identifier: tzID) ?? .current }
    var coordinates: (lat: Double, lon: Double) {
        Locations.coordinates(tzID: tzID, label: label, lat: lat, lon: lon)
    }

    /// Time zone ids keep some older Russian-derived spellings (Europe/Kiev); show the Ukrainian ones.
    nonisolated static let spelling: [String: String] = [
        "Kiev": "Kyiv", "Zaporozhye": "Zaporizhzhia", "Uzhgorod": "Uzhhorod",
    ]

    /// The city part of a time zone id, as written in the id ("Europe/Kiev" → "Kiev").
    nonisolated static func rawCityName(_ tzID: String) -> String {
        if tzID == "UTC" { return "UTC" }
        let last = tzID.split(separator: "/").last.map(String.init) ?? tzID
        return last.replacingOccurrences(of: "_", with: " ")
    }

    /// The city name to show ("Europe/Kiev" → "Kyiv").
    nonisolated static func cityName(_ tzID: String) -> String {
        let raw = rawCityName(tzID)
        return spelling[raw] ?? raw
    }
}

/// A moment saved from the app, shown by the Pinned widget.
struct PinnedMoment: Identifiable, Codable, Hashable {
    var id = UUID()
    var name: String
    var date: Date
}

/// Everything the app saves. Optional fields were added later, so older saved data still loads.
struct SavedState: Codable {
    var places: [Place]
    var homeID: UUID
    var office: OfficeHours          // default hours, used when office hours are switched on for a place
    var minimal: Bool
    var showSky: Bool?
    var showOffice: Bool?
    var sleep: QuietHours?
    var pins: [PinnedMoment]?
    var perPlaceOffice: Bool?        // true once office hours moved from app-wide to per place

    static let key = "timebands.v1"

    /// Reads the shared copy first, then the copy older versions kept inside the app only.
    static func load() -> SavedState? {
        for store in [AppGroup.defaults, UserDefaults.standard] {
            if let data = store.data(forKey: key),
               let state = try? JSONDecoder().decode(SavedState.self, from: data),
               !state.places.isEmpty {
                return state
            }
        }
        return nil
    }

    func save() {
        if let data = try? JSONEncoder().encode(self) {
            AppGroup.defaults.set(data, forKey: Self.key)
        }
    }

    var home: Place { places.first { $0.id == homeID } ?? places[0] }

    /// First-run places, also used by widget previews before the app has saved anything.
    static func initial() -> SavedState {
        let hours = OfficeHours()
        var list = [
            Place(tzID: "Europe/Berlin", label: "Berlin", office: hours),
            Place(tzID: "Europe/London", label: "London", office: hours),
            Place(tzID: "America/New_York", label: "New York", office: hours),
            Place(tzID: "America/Los_Angeles", label: "San Francisco", office: hours),
            Place(tzID: "Asia/Kolkata", label: "Mumbai", office: hours),
            Place(tzID: "Asia/Tokyo", label: "Tokyo", office: hours),
        ]
        let mine = TimeZone.current.identifier
        if !list.contains(where: { $0.tzID == mine }) {
            list.insert(Place(tzID: mine, label: Place.cityName(mine), office: hours), at: 0)
        }
        let home = list.first(where: { $0.tzID == mine })?.id ?? list[0].id
        return SavedState(places: list, homeID: home, office: hours, minimal: false,
                          showSky: true, showOffice: true, sleep: QuietHours(), pins: [],
                          perPlaceOffice: true)
    }
}
