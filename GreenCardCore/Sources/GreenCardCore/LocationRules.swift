import Foundation

/// One location reading, reduced to what the app keeps: the calendar day it was taken on (in the time zone the phone was
/// in at that moment) and the country result. Coordinates are used only for the new-place check and then rounded.
struct LocationFix: Hashable {
    var day: CivilDate
    var region: PlaceRegion
    /// Within 50 km of a border: needs a second reading in the same country before a trip opens or closes.
    var nearBorder: Bool = false

    /// Converts the reading's time to a calendar day *when it is recorded*, in the zone the phone is in then. A stored
    /// `Date` converted later (after the phone switched to another zone) could land on a different day.
    init(date: Date, timeZone: TimeZone, region: PlaceRegion, nearBorder: Bool = false) {
        self.day = CivilDate(date, in: timeZone)
        self.region = region
        self.nearBorder = nearBorder
    }

    init(day: CivilDate, region: PlaceRegion, nearBorder: Bool = false) {
        self.day = day
        self.region = region
        self.nearBorder = nearBorder
    }
}

/// What the trip detector remembers between readings. Small, kept on the phone, deleted with the location history.
struct TravelState: Codable, Hashable {
    /// The last day a reading put the phone in the US.
    var lastUSDay: CivilDate?
    /// Where the phone is, as last confirmed (nil: not known yet).
    var confirmed: PlaceRegion?
    /// A first near-border reading in the other country, waiting for a second one.
    var pending: PlaceRegion?
    var pendingDay: CivilDate?
    /// The trip being tracked while abroad (detected, or a typed/planned one that matched).
    var openTripID: UUID?
    /// Time of the newest reading applied. Older readings that arrive later (a visit's departure is reported late, a
    /// cached location at launch) are ignored, so they can't reopen a trip that already ended.
    var lastFixAt: Date?
}

/// Turns location readings into trips.
///
/// - Departure: the day of the last reading in the US (USCIS counts the departure day as a day in the US, so this can only
///   overstate days abroad, never understate them). If the last US reading is more than `maxGapDays` old, the first
///   reading abroad is used instead and the person is asked to check the date.
/// - Return: the day of the first reading back in the US (the return day also counts as a day in the US).
/// - Same-day trips (back the day they left) are not kept: they have no days abroad.
/// - A reading abroad on a day already covered by a trip the person typed (or planned) adopts that trip instead of adding one.
enum TripDetector {
    static let maxGapDays = 14

    enum Event: Equatable {
        case departed(Trip)
        case returned(Trip)
    }

    @discardableResult
    static func apply(_ fix: LocationFix, state: inout TravelState, trips: inout [Trip]) -> Event? {
        guard fix.region != .uncertain else { return nil }
        if fix.region == state.confirmed {
            state.pending = nil; state.pendingDay = nil
            if fix.region == .unitedStates { state.lastUSDay = Swift.max(state.lastUSDay ?? fix.day, fix.day) }
            return nil
        }
        // A change of country near a border needs a second reading to confirm it.
        var firstDay = fix.day
        if state.pending == fix.region, let pd = state.pendingDay {
            firstDay = Swift.min(pd, fix.day)
        } else if fix.nearBorder && state.confirmed != nil {
            state.pending = fix.region; state.pendingDay = fix.day
            return nil
        }
        state.pending = nil; state.pendingDay = nil
        let previous = state.confirmed
        state.confirmed = fix.region

        switch fix.region {
        case .unitedStates:
            state.lastUSDay = Swift.max(state.lastUSDay ?? fix.day, fix.day)
            defer { state.openTripID = nil }
            guard previous == .abroad, let id = state.openTripID, let i = trips.firstIndex(where: { $0.id == id }) else { return nil }
            var t = trips[i]
            t.returned = Swift.max(firstDay, t.departed)
            if t.detected == true && t.returned! <= t.departed {
                trips.remove(at: i)     // same-day trip: no days abroad
                return nil
            }
            trips[i] = t
            return .returned(t)
        case .abroad:
            var departed = firstDay
            if let us = state.lastUSDay, us <= firstDay, us.days(to: firstDay) <= maxGapDays { departed = us }
            // A typed or planned trip that covers the day, or starts within a few days of it (left early or late).
            if let i = trips.firstIndex(where: { t in
                let lo = t.departed.adding(days: -3), hi = t.returned ?? CivilDate(9999, 12, 31)
                return lo <= firstDay && firstDay <= hi
            }) {
                var t = trips[i]
                if t.departed > firstDay { t.departed = departed }
                // The person is abroad now: the planned return date is replaced by the real one when they're back, and
                // until then the trip counts as ongoing (return-by dates, 150/170/335/355-day reminders).
                t.returned = nil
                trips[i] = t
                state.openTripID = t.id
                return .departed(t)
            }
            let t = Trip(departed: departed, returned: nil, note: "", detected: true)
            trips.append(t)
            state.openTripID = t.id
            return .departed(t)
        case .uncertain:
            return nil
        }
    }

    /// Runs a list of readings through the detector (used by tests).
    static func run(_ fixes: [LocationFix], trips: [Trip] = [], state: TravelState = TravelState()) -> (trips: [Trip], state: TravelState) {
        var s = state, t = trips
        for f in fixes { apply(f, state: &s, trips: &t) }
        return (t, s)
    }
}

/// A place, rounded to 0.01° (about 1 km): enough to tell "the same town", not a street address.
struct CoarsePlace: Codable, Hashable {
    var latitude: Double
    var longitude: Double

    init(latitude: Double, longitude: Double) {
        self.latitude = (latitude * 100).rounded() / 100
        self.longitude = (longitude * 100).rounded() / 100
    }

    func distanceKm(to o: CoarsePlace) -> Double {
        // Haversine: accurate enough for a 25 km radius anywhere.
        let r = 6371.0, rad = Double.pi / 180
        let dLat = (o.latitude - latitude) * rad, dLon = (o.longitude - longitude) * rad
        let a = sin(dLat / 2) * sin(dLat / 2) + cos(latitude * rad) * cos(o.latitude * rad) * sin(dLon / 2) * sin(dLon / 2)
        return 2 * r * asin(Swift.min(1, a.squareRoot()))
    }
}

/// The "Have you moved?" check: a stay of 5 days in a row somewhere in the US that is clearly away from home.
struct PlaceWatch: Codable, Hashable {
    struct Stay: Codable, Hashable {
        var place: CoarsePlace
        /// First day seen there.
        var arrived: CivilDate
        /// Last day a reading put the phone there (nil in data saved before this field existed: treated as `arrived`).
        var lastSeen: CivilDate?
        /// The person answered "No" or "Ask me later" for this stay.
        var answered: Bool = false
        var snoozedUntil: CivilDate?
    }
    var home: CoarsePlace?
    var homeSetOn: CivilDate?
    /// Places the person said they had not moved to: never asked about again.
    var declined: [CoarsePlace] = []
    var stay: Stay?
}

enum NewPlaceRule {
    /// "Clearly away from home": farther than this from the home area.
    static let awayKm = 25.0
    /// Readings within this distance of where a stay began belong to the same stay.
    static let sameStayKm = 25.0
    /// Ask after this many calendar days in a row (the arrival day counts as day 1).
    static let minDays = 5

    /// Records a reading. Only places in the US count (a stay abroad is a trip; the 10-day address rule is about US
    /// addresses), and nothing is asked until a home area is saved. Returns true when the reading starts a new stay.
    @discardableResult
    static func record(_ place: CoarsePlace, region: PlaceRegion, on day: CivilDate, watch w: inout PlaceWatch) -> Bool {
        guard region != .uncertain else { return false }
        guard region == .unitedStates else { w.stay = nil; return false }
        guard let home = w.home else { return false }
        if place.distanceKm(to: home) <= awayKm { w.stay = nil; return false }
        if let s = w.stay, place.distanceKm(to: s.place) <= sameStayKm {
            w.stay?.lastSeen = Swift.max(s.lastSeen ?? s.arrived, day)
            return false
        }
        w.stay = PlaceWatch.Stay(place: place, arrived: day, lastSeen: day)
        return true
    }

    /// Days in a row at the current stay, counting today. A phone that doesn't move sends no readings, so the stay lasts
    /// until a reading puts it somewhere else.
    static func daysAtStay(_ w: PlaceWatch, today: CivilDate) -> Int {
        guard let s = w.stay, s.arrived <= today else { return 0 }
        return s.arrived.days(to: today) + 1
    }

    static func isDeclined(_ place: CoarsePlace, _ w: PlaceWatch) -> Bool {
        w.declined.contains { $0.distanceKm(to: place) <= sameStayKm }
    }

    /// The stay to ask "Have you moved?" about today, if any.
    ///
    /// With background location, a trip away from the place would have sent a reading, so elapsed days are enough. With
    /// readings only when the app is opened (`needsSighting`), a reading must show the phone still there on day 5 or later.
    static func question(_ w: PlaceWatch, today: CivilDate, needsSighting: Bool = false) -> PlaceWatch.Stay? {
        guard let s = w.stay, !s.answered, !isDeclined(s.place, w), daysAtStay(w, today: today) >= minDays else { return nil }
        if needsSighting && (s.lastSeen ?? s.arrived) < s.arrived.adding(days: minDays - 1) { return nil }
        if let snooze = s.snoozedUntil, today < snooze { return nil }
        return s
    }

    /// The day the question becomes due (the 5th day), for a reminder; nil when it will never be asked.
    static func questionDay(_ w: PlaceWatch) -> CivilDate? {
        guard let s = w.stay, !s.answered, !isDeclined(s.place, w) else { return nil }
        let due = s.arrived.adding(days: minDays - 1)
        if let snooze = s.snoozedUntil { return Swift.max(due, snooze) }
        return due
    }

    /// "No, I haven't moved": never ask about this place again.
    static func declineStay(_ w: inout PlaceWatch) {
        guard let s = w.stay else { return }
        w.declined.append(s.place)
        w.stay?.answered = true
    }

    /// "Ask me later": ask again in 3 days if still there.
    static func snooze(_ w: inout PlaceWatch, today: CivilDate) {
        w.stay?.snoozedUntil = today.adding(days: 3)
    }

    /// "Yes, I moved": the new place becomes home.
    static func acceptMove(_ w: inout PlaceWatch, today: CivilDate) {
        guard let s = w.stay else { return }
        w.home = s.place
        w.homeSetOn = today
        w.stay = nil
    }
}

/// Whether and how the app uses location. Off unless the person turns it on.
enum LocationMode: String, Codable, CaseIterable {
    case off
    /// Checks once each time the app is opened ("While Using" permission).
    case whenInUse
    /// Also notices big moves and visits while the app is closed ("Always" permission; low-power services only).
    case background
}

/// A reading waiting to be applied (for example while the phone is locked and the profile file can't be opened).
/// Holds no coordinates beyond the rounded place, and the place only for readings in the US.
struct QueuedFix: Codable, Hashable {
    var day: CivilDate
    var region: PlaceRegion
    var nearBorder: Bool
    var place: CoarsePlace?
    /// When the reading was taken (nil in tests and in queues saved before this field existed).
    var at: Date?
}

/// Everything location-related the app keeps, in its own file so "Delete location history" is one step.
struct LocationData: Codable, Hashable {
    var mode: LocationMode = .off
    var travel = TravelState()
    var places = PlaceWatch()
    var queue: [QueuedFix] = []
    /// "Use where I am now as home": the next reading in the US becomes the home area.
    var setHomeOnNextFix = false
}

enum LocationProcessor {
    /// Applies queued readings in order: trips first, then the home area and the new-place check. Returns trip events.
    static func process(_ data: inout LocationData, trips: inout [Trip]) -> [TripDetector.Event] {
        var events: [TripDetector.Event] = []
        // Oldest first; drop readings older than one already applied (see TravelState.lastFixAt).
        let ordered = data.queue.enumerated().sorted { a, b in
            switch (a.element.at, b.element.at) {
            case let (x?, y?) where x != y: return x < y
            default: return a.offset < b.offset
            }
        }.map(\.element)
        for q in ordered {
            if let at = q.at {
                if let last = data.travel.lastFixAt, at <= last { continue }
                data.travel.lastFixAt = at
            }
            if let e = TripDetector.apply(LocationFix(day: q.day, region: q.region, nearBorder: q.nearBorder), state: &data.travel, trips: &trips) {
                events.append(e)
            }
            guard let place = q.place, q.region == .unitedStates else {
                if q.region == .abroad { data.places.stay = nil }
                continue
            }
            if data.setHomeOnNextFix || data.places.home == nil {
                data.places.home = place
                data.places.homeSetOn = q.day
                data.places.stay = nil
                data.setHomeOnNextFix = false
                continue
            }
            NewPlaceRule.record(place, region: q.region, on: q.day, watch: &data.places)
        }
        data.queue = []
        return events
    }

    /// "Delete location history": forgets home, places, answers and the trip detector's state. Trips stay (they are the
    /// person's record) unless `alsoDetectedTrips`, which removes trips the app found and the person never edited.
    static func deleteHistory(_ data: inout LocationData, trips: inout [Trip], alsoDetectedTrips: Bool) {
        let mode = data.mode
        data = LocationData()
        data.mode = mode
        if alsoDetectedTrips { trips.removeAll { $0.detected == true } }
    }
}
