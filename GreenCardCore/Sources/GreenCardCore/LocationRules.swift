import Foundation

struct LocationFix: Hashable {
    var day: CivilDate
    var region: PlaceRegion
    var nearBorder: Bool = false
}

extension LocationFix {
    /// Converts `date` to a civil day in the phone's zone *at recording time* so later TZ changes can't shift it.
    init(date: Date, timeZone: TimeZone, region: PlaceRegion, nearBorder: Bool = false) {
        self.init(day: CivilDate(date, in: timeZone), region: region, nearBorder: nearBorder)
    }
}

struct TravelState: Codable, Hashable {
    var lastUSDay: CivilDate?
    var confirmed: PlaceRegion?
    var pending: PlaceRegion?
    var pendingDay: CivilDate?
    var openTripID: UUID?
    /// Newest applied timestamp; older late-arriving fixes are ignored so they can't reopen ended trips.
    var lastFixAt: Date?
}

enum TripDetector {
    static let maxGapDays = 14

    enum Event: Equatable { case departed(Trip), returned(Trip) }

    @discardableResult
    static func apply(_ fix: LocationFix, state: inout TravelState, trips: inout [Trip]) -> Event? {
        guard fix.region != .uncertain else { return nil }
        if fix.region == state.confirmed {
            state.pending = nil; state.pendingDay = nil
            if fix.region == .unitedStates { state.lastUSDay = Swift.max(state.lastUSDay ?? fix.day, fix.day) }
            return nil
        }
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

        if fix.region == .unitedStates {
            state.lastUSDay = Swift.max(state.lastUSDay ?? fix.day, fix.day)
            defer { state.openTripID = nil }
            guard previous == .abroad, let id = state.openTripID, let i = trips.firstIndex(where: { $0.id == id }) else { return nil }
            var t = trips[i]
            t.returned = Swift.max(firstDay, t.departed)
            if t.detected == true && t.returned! <= t.departed { trips.remove(at: i); return nil }
            trips[i] = t
            return .returned(t)
        }
        var departed = firstDay
        if let us = state.lastUSDay, us <= firstDay, us.days(to: firstDay) <= maxGapDays { departed = us }
        let trip: Trip
        if let i = trips.firstIndex(where: { $0.departed.adding(days: -3) <= firstDay && firstDay <= ($0.returned ?? CivilDate(9999, 12, 31)) }) {
            var t = trips[i]
            if t.departed > firstDay { t.departed = departed }
            t.returned = nil    // ongoing until actually back
            trips[i] = t
            trip = t
        } else {
            trip = Trip(departed: departed, returned: nil, note: "", detected: true)
            trips.append(trip)
        }
        state.openTripID = trip.id
        return .departed(trip)
    }

    static func run(_ fixes: [LocationFix], trips: [Trip] = [], state: TravelState = TravelState()) -> (trips: [Trip], state: TravelState) {
        var s = state, t = trips
        for f in fixes { apply(f, state: &s, trips: &t) }
        return (t, s)
    }
}

/// Rounded to 0.01° (~1 km) so exact addresses are never stored.
struct CoarsePlace: Codable, Hashable {
    var latitude, longitude: Double

    init(latitude: Double, longitude: Double) {
        self.latitude = (latitude * 100).rounded() / 100
        self.longitude = (longitude * 100).rounded() / 100
    }

    func distanceKm(to o: CoarsePlace) -> Double {
        let r = 6371.0, rad = Double.pi / 180
        let dLat = (o.latitude - latitude) * rad, dLon = (o.longitude - longitude) * rad
        let a = sin(dLat / 2) * sin(dLat / 2) + cos(latitude * rad) * cos(o.latitude * rad) * sin(dLon / 2) * sin(dLon / 2)
        return 2 * r * asin(Swift.min(1, a.squareRoot()))
    }
}

struct PlaceWatch: Codable, Hashable {
    struct Stay: Codable, Hashable {
        var place: CoarsePlace
        var arrived: CivilDate
        /// Nil in older saved data (treated as `arrived`).
        var lastSeen: CivilDate?
        var answered: Bool = false
        var snoozedUntil: CivilDate?
    }
    var home: CoarsePlace?
    var homeSetOn: CivilDate?
    var declined: [CoarsePlace] = []
    var stay: Stay?
}

enum NewPlaceRule {
    static let awayKm = 25.0
    static let sameStayKm = 25.0
    static let minDays = 5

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

    static func daysAtStay(_ w: PlaceWatch, today: CivilDate) -> Int {
        guard let s = w.stay, s.arrived <= today else { return 0 }
        return s.arrived.days(to: today) + 1
    }

    static func isDeclined(_ place: CoarsePlace, _ w: PlaceWatch) -> Bool {
        w.declined.contains { $0.distanceKm(to: place) <= sameStayKm }
    }

    /// With foreground-only readings (`needsSighting`), require a sighting on day 5+ before asking.
    static func question(_ w: PlaceWatch, today: CivilDate, needsSighting: Bool = false) -> PlaceWatch.Stay? {
        guard let s = w.stay, !s.answered, !isDeclined(s.place, w), daysAtStay(w, today: today) >= minDays else { return nil }
        if needsSighting && (s.lastSeen ?? s.arrived) < s.arrived.adding(days: minDays - 1) { return nil }
        if let snooze = s.snoozedUntil, today < snooze { return nil }
        return s
    }

    static func questionDay(_ w: PlaceWatch) -> CivilDate? {
        guard let s = w.stay, !s.answered, !isDeclined(s.place, w) else { return nil }
        let due = s.arrived.adding(days: minDays - 1)
        return s.snoozedUntil.map { Swift.max(due, $0) } ?? due
    }

    static func declineStay(_ w: inout PlaceWatch) {
        guard let s = w.stay else { return }
        w.declined.append(s.place)
        w.stay?.answered = true
    }

    static func snooze(_ w: inout PlaceWatch, today: CivilDate) { w.stay?.snoozedUntil = today.adding(days: 3) }

    static func acceptMove(_ w: inout PlaceWatch, today: CivilDate) {
        guard let s = w.stay else { return }
        w.home = s.place; w.homeSetOn = today; w.stay = nil
    }
}

enum LocationMode: String, Codable, CaseIterable { case off, whenInUse, background }

struct QueuedFix: Codable, Hashable {
    var day: CivilDate
    var region: PlaceRegion
    var nearBorder: Bool
    var place: CoarsePlace?
    var at: Date?
}

struct LocationData: Codable, Hashable {
    var mode: LocationMode = .off
    var travel = TravelState()
    var places = PlaceWatch()
    var queue: [QueuedFix] = []
    var setHomeOnNextFix = false
}

enum LocationProcessor {
    static func process(_ data: inout LocationData, trips: inout [Trip]) -> [TripDetector.Event] {
        var events: [TripDetector.Event] = []
        // Strict weak ordering: nil timestamps first, then chronological, preserving queue order on ties.
        let ordered = data.queue.enumerated().sorted { a, b in
            switch (a.element.at, b.element.at) {
            case let (x?, y?) where x != y: return x < y
            case (nil, _?): return true
            case (_?, nil): return false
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
                data.places.home = place; data.places.homeSetOn = q.day
                data.places.stay = nil; data.setHomeOnNextFix = false
                continue
            }
            NewPlaceRule.record(place, region: q.region, on: q.day, watch: &data.places)
        }
        data.queue = []
        return events
    }

    static func deleteHistory(_ data: inout LocationData, trips: inout [Trip], alsoDetectedTrips: Bool) {
        data = LocationData(mode: data.mode)
        if alsoDetectedTrips { trips.removeAll { $0.detected == true } }
    }
}
