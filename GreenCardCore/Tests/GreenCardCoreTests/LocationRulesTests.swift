import XCTest
@testable import GreenCardCore

private func d(_ s: String) -> CivilDate { CivilDate(iso: s)! }
private func us(_ s: String, near: Bool = false) -> LocationFix { LocationFix(day: d(s), region: .unitedStates, nearBorder: near) }
private func abroad(_ s: String, near: Bool = false) -> LocationFix { LocationFix(day: d(s), region: .abroad, nearBorder: near) }
private func unsure(_ s: String) -> LocationFix { LocationFix(day: d(s), region: .uncertain, nearBorder: true) }

final class TripDetectorTests: XCTestCase {
    func testDepartureIsLastUSDayAndReturnIsFirstUSDay() {
        let r = TripDetector.run([us("2027-03-01"), us("2027-03-04"), abroad("2027-03-06"), abroad("2027-03-20"), us("2027-03-22"), us("2027-03-23")])
        XCTAssertEqual(r.trips.count, 1)
        let t = r.trips[0]
        XCTAssertEqual(t.departed, d("2027-03-04"))
        XCTAssertEqual(t.returned, d("2027-03-22"))
        XCTAssertEqual(t.detected, true)
        // USCIS: the departure and return days are days in the US. March 5 through 21 = 17 days abroad.
        XCTAssertEqual(t.daysAbroad(today: d("2027-04-01")), 17)
        XCTAssertNil(r.state.openTripID)
    }

    func testOngoingTripCountsToToday() {
        let r = TripDetector.run([us("2027-03-01"), abroad("2027-03-02")])
        XCTAssertNil(r.trips[0].returned)
        XCTAssertEqual(r.trips[0].daysAbroad(today: d("2027-03-11")), 10)
        XCTAssertEqual(r.state.openTripID, r.trips[0].id)
    }

    func testSameDayTripIsDropped() {
        let r = TripDetector.run([us("2027-05-01"), abroad("2027-05-01"), us("2027-05-01")])
        XCTAssertTrue(r.trips.isEmpty)
    }

    func testOvernightTripIsKeptWithZeroDaysAbroad() {
        let r = TripDetector.run([us("2027-05-01"), abroad("2027-05-01"), us("2027-05-02")])
        XCTAssertEqual(r.trips.count, 1)
        XCTAssertEqual(r.trips[0].daysAbroad(today: d("2027-06-01")), 0)
    }

    func testLongGapUsesFirstAbroadDay() {
        let r = TripDetector.run([us("2027-01-01"), abroad("2027-02-01")])
        XCTAssertEqual(r.trips[0].departed, d("2027-02-01"))
    }

    func testUncertainReadingsChangeNothing() {
        let r = TripDetector.run([us("2027-03-01"), unsure("2027-03-02"), unsure("2027-03-03"), us("2027-03-04")])
        XCTAssertTrue(r.trips.isEmpty)
        XCTAssertEqual(r.state.lastUSDay, d("2027-03-04"))
    }

    func testNearBorderNeedsTwoReadings() {
        // One reading across the border, then back: no trip.
        var r = TripDetector.run([us("2027-03-01"), abroad("2027-03-02", near: true), us("2027-03-02", near: true)])
        XCTAssertTrue(r.trips.isEmpty)
        // Two readings abroad in a row: a trip that starts on the last US day.
        r = TripDetector.run([us("2027-03-01"), abroad("2027-03-02", near: true), abroad("2027-03-03", near: true)])
        XCTAssertEqual(r.trips.count, 1)
        XCTAssertEqual(r.trips[0].departed, d("2027-03-01"))
        // Coming back near the border: the return is the first of the two US readings.
        r = TripDetector.run([us("2027-03-10", near: true), us("2027-03-11", near: true)], trips: r.trips, state: r.state)
        XCTAssertEqual(r.trips[0].returned, d("2027-03-10"))
    }

    func testFarFromBorderOneReadingIsEnough() {
        let r = TripDetector.run([us("2027-03-01"), abroad("2027-03-02")])
        XCTAssertEqual(r.trips.count, 1)
    }

    func testAdoptsTypedOrPlannedTrip() {
        let planned = Trip(departed: d("2027-07-10"), returned: d("2027-07-24"), note: "Planned vacation")
        // Left two days early and came back late: the planned trip is updated, not duplicated.
        let r = TripDetector.run([us("2027-07-07"), abroad("2027-07-08"), us("2027-07-26")], trips: [planned])
        XCTAssertEqual(r.trips.count, 1)
        XCTAssertEqual(r.trips[0].id, planned.id)
        XCTAssertEqual(r.trips[0].departed, d("2027-07-07"))
        XCTAssertEqual(r.trips[0].returned, d("2027-07-26"))
        XCTAssertEqual(r.trips[0].note, "Planned vacation")
        XCTAssertNil(r.trips[0].detected)
    }

    func testAdoptedPlannedTripBecomesOngoingWhileAbroad() {
        // Planned two weeks, still away: the planned return date no longer applies, so the long-trip warnings do.
        let planned = Trip(departed: d("2027-07-10"), returned: d("2027-07-24"), note: "Planned vacation")
        var p = Profile(cardType: .tenYear, residentSince: d("2020-01-15"), cardExpires: d("2030-01-15"))
        p.trips = TripDetector.run([us("2027-07-09"), abroad("2027-07-10")], trips: [planned]).trips
        XCTAssertNil(p.trips[0].returned)
        let plan = ReminderPlanner.plan(p, today: d("2027-08-01"))
        XCTAssertTrue(plan.contains { $0.kind == .trip150 && $0.fireOn == d("2027-12-07") })
    }

    func testDeletedOpenTripIsNotRecreatedUntilBackHome() {
        var r = TripDetector.run([us("2027-03-01"), abroad("2027-03-02")])
        r.trips.removeAll()     // the person deleted it
        r = TripDetector.run([abroad("2027-03-05"), abroad("2027-03-09"), us("2027-03-12")], trips: r.trips, state: r.state)
        XCTAssertTrue(r.trips.isEmpty)
        r = TripDetector.run([abroad("2027-03-20")], trips: r.trips, state: r.state)
        XCTAssertEqual(r.trips.count, 1)
        XCTAssertEqual(r.trips[0].departed, d("2027-03-12"))
    }

    func testEventsReported() {
        var s = TravelState(), trips: [Trip] = []
        XCTAssertNil(TripDetector.apply(us("2027-03-01"), state: &s, trips: &trips))
        guard case .departed? = TripDetector.apply(abroad("2027-03-02"), state: &s, trips: &trips) else { return XCTFail("no departure") }
        XCTAssertNil(TripDetector.apply(abroad("2027-03-03"), state: &s, trips: &trips))
        guard case .returned? = TripDetector.apply(us("2027-03-09"), state: &s, trips: &trips) else { return XCTFail("no return") }
    }

    /// The day of a reading is the day on the phone's clock in the zone it was in at that moment.
    func testReadingDayUsesTheZoneAtTheTime() {
        // 2027-03-01 23:30 in Tokyo is 2027-03-01 14:30 UTC and 09:30 in New York: March 1 in all three.
        let tokyo = TimeZone(identifier: "Asia/Tokyo")!, ny = TimeZone(identifier: "America/New_York")!
        var c = DateComponents(); c.year = 2027; c.month = 3; c.day = 1; c.hour = 23; c.minute = 30
        var cal = Calendar(identifier: .gregorian); cal.timeZone = tokyo
        let lateTokyo = cal.date(from: c)!
        XCTAssertEqual(LocationFix(date: lateTokyo, timeZone: tokyo, region: .abroad).day, d("2027-03-01"))
        // 2027-03-02 00:30 in Tokyo is still March 1 in New York: the day recorded is Tokyo's.
        c.day = 2; c.hour = 0
        let afterMidnight = cal.date(from: c)!
        XCTAssertEqual(LocationFix(date: afterMidnight, timeZone: tokyo, region: .abroad).day, d("2027-03-02"))
        XCTAssertEqual(LocationFix(date: afterMidnight, timeZone: ny, region: .abroad).day, d("2027-03-01"))
        // A flight home that lands "before it left" by the clock: Tokyo 2027-03-10 17:00 → New York 2027-03-10 16:00.
        let r = TripDetector.run([LocationFix(date: afterMidnight, timeZone: tokyo, region: .abroad),
                                  LocationFix(day: d("2027-03-10"), region: .unitedStates)],
                                 state: TravelState(lastUSDay: d("2027-02-28"), confirmed: .unitedStates))
        XCTAssertEqual(r.trips[0].departed, d("2027-02-28"))
        XCTAssertEqual(r.trips[0].returned, d("2027-03-10"))
        XCTAssertEqual(r.trips[0].daysAbroad(today: d("2027-04-01")), 9)
    }

    func testDaylightSavingDoesNotMoveDays() {
        // US clocks spring forward on 2027-03-14; the count is by calendar day, so the trip is still 9 days abroad.
        let r = TripDetector.run([us("2027-03-10"), abroad("2027-03-11"), us("2027-03-20")])
        XCTAssertEqual(r.trips[0].daysAbroad(today: d("2027-04-01")), 9)
    }
}

final class NewPlaceRuleTests: XCTestCase {
    let home = CoarsePlace(latitude: 41.88, longitude: -87.63)          // Chicago
    let milwaukee = CoarsePlace(latitude: 43.04, longitude: -87.91)     // about 130 km away
    let evanston = CoarsePlace(latitude: 42.05, longitude: -87.68)      // about 19 km away: still "home area"

    func watch() -> PlaceWatch { PlaceWatch(home: home, homeSetOn: d("2027-01-01")) }

    func testCoarsePlaceRoundsToAboutOneKilometre() {
        let p = CoarsePlace(latitude: 41.878_123, longitude: -87.629_987)
        XCTAssertEqual(p.latitude, 41.88)
        XCTAssertEqual(p.longitude, -87.63)
        XCTAssertEqual(home.distanceKm(to: milwaukee), 133, accuracy: 3)
    }

    func testAsksOnTheFifthDayInARow() {
        var w = watch()
        XCTAssertTrue(NewPlaceRule.record(milwaukee, region: .unitedStates, on: d("2027-05-01"), watch: &w))
        XCTAssertNil(NewPlaceRule.question(w, today: d("2027-05-04")))          // day 4
        XCTAssertNotNil(NewPlaceRule.question(w, today: d("2027-05-05")))       // day 5
        XCTAssertEqual(NewPlaceRule.questionDay(w), d("2027-05-05"))
        // More readings in the same town don't restart the count.
        NewPlaceRule.record(CoarsePlace(latitude: 43.07, longitude: -87.88), region: .unitedStates, on: d("2027-05-03"), watch: &w)
        XCTAssertEqual(w.stay?.arrived, d("2027-05-01"))
    }

    func testGoingHomeEndsTheStay() {
        var w = watch()
        NewPlaceRule.record(milwaukee, region: .unitedStates, on: d("2027-05-01"), watch: &w)
        NewPlaceRule.record(home, region: .unitedStates, on: d("2027-05-03"), watch: &w)
        NewPlaceRule.record(milwaukee, region: .unitedStates, on: d("2027-05-04"), watch: &w)
        XCTAssertNil(NewPlaceRule.question(w, today: d("2027-05-07")))          // only 4 days in a row
        XCTAssertNotNil(NewPlaceRule.question(w, today: d("2027-05-08")))
    }

    func testNearHomeIsNotANewPlace() {
        var w = watch()
        XCTAssertFalse(NewPlaceRule.record(evanston, region: .unitedStates, on: d("2027-05-01"), watch: &w))
        XCTAssertNil(NewPlaceRule.question(w, today: d("2027-05-20")))
    }

    func testAbroadAndUncertainDontCount() {
        var w = watch()
        XCTAssertFalse(NewPlaceRule.record(CoarsePlace(latitude: 43.65, longitude: -79.38), region: .abroad, on: d("2027-05-01"), watch: &w))
        XCTAssertNil(w.stay)
        NewPlaceRule.record(milwaukee, region: .unitedStates, on: d("2027-05-01"), watch: &w)
        NewPlaceRule.record(milwaukee, region: .uncertain, on: d("2027-05-02"), watch: &w)
        XCTAssertNotNil(w.stay)
        NewPlaceRule.record(milwaukee, region: .abroad, on: d("2027-05-03"), watch: &w)
        XCTAssertNil(w.stay)
    }

    func testNoHomeNoQuestion() {
        var w = PlaceWatch()
        XCTAssertFalse(NewPlaceRule.record(milwaukee, region: .unitedStates, on: d("2027-05-01"), watch: &w))
        XCTAssertNil(NewPlaceRule.question(w, today: d("2027-05-30")))
    }

    func testNoMeansNeverAskAgainForThatPlace() {
        var w = watch()
        NewPlaceRule.record(milwaukee, region: .unitedStates, on: d("2027-05-01"), watch: &w)
        NewPlaceRule.declineStay(&w)
        XCTAssertNil(NewPlaceRule.question(w, today: d("2027-05-06")))
        XCTAssertNil(NewPlaceRule.questionDay(w))
        // Home, then back to Milwaukee a month later for a week: still not asked.
        NewPlaceRule.record(home, region: .unitedStates, on: d("2027-05-10"), watch: &w)
        NewPlaceRule.record(milwaukee, region: .unitedStates, on: d("2027-06-01"), watch: &w)
        XCTAssertNil(NewPlaceRule.question(w, today: d("2027-06-09")))
        // A different town is asked about.
        NewPlaceRule.record(CoarsePlace(latitude: 39.77, longitude: -86.16), region: .unitedStates, on: d("2027-07-01"), watch: &w)
        XCTAssertNotNil(NewPlaceRule.question(w, today: d("2027-07-05")))
    }

    func testOpenAppModeNeedsASightingOnDayFive() {
        var w = watch()
        NewPlaceRule.record(milwaukee, region: .unitedStates, on: d("2027-05-01"), watch: &w)
        // Only one reading, on day 1: with background location that's enough, without it the person may have left.
        XCTAssertNotNil(NewPlaceRule.question(w, today: d("2027-05-06")))
        XCTAssertNil(NewPlaceRule.question(w, today: d("2027-05-06"), needsSighting: true))
        NewPlaceRule.record(milwaukee, region: .unitedStates, on: d("2027-05-04"), watch: &w)
        XCTAssertNil(NewPlaceRule.question(w, today: d("2027-05-06"), needsSighting: true))
        NewPlaceRule.record(milwaukee, region: .unitedStates, on: d("2027-05-05"), watch: &w)
        XCTAssertEqual(w.stay?.lastSeen, d("2027-05-05"))
        XCTAssertNotNil(NewPlaceRule.question(w, today: d("2027-05-05"), needsSighting: true))
    }

    func testAskLaterWaitsThreeDays() {
        var w = watch()
        NewPlaceRule.record(milwaukee, region: .unitedStates, on: d("2027-05-01"), watch: &w)
        NewPlaceRule.snooze(&w, today: d("2027-05-05"))
        XCTAssertNil(NewPlaceRule.question(w, today: d("2027-05-07")))
        XCTAssertNotNil(NewPlaceRule.question(w, today: d("2027-05-08")))
        XCTAssertEqual(NewPlaceRule.questionDay(w), d("2027-05-08"))
    }

    func testYesMakesTheNewPlaceHome() {
        var w = watch()
        NewPlaceRule.record(milwaukee, region: .unitedStates, on: d("2027-05-01"), watch: &w)
        NewPlaceRule.acceptMove(&w, today: d("2027-05-05"))
        XCTAssertEqual(w.home, milwaukee)
        XCTAssertNil(w.stay)
        XCTAssertFalse(NewPlaceRule.record(milwaukee, region: .unitedStates, on: d("2027-05-06"), watch: &w))
    }
}

final class LocationProcessorTests: XCTestCase {
    let chicago = CoarsePlace(latitude: 41.88, longitude: -87.63)
    let milwaukee = CoarsePlace(latitude: 43.04, longitude: -87.91)

    func testFirstUSReadingSetsHomeThenStaysAreWatched() {
        var data = LocationData(mode: .background)
        var trips: [Trip] = []
        data.queue = [QueuedFix(day: d("2027-05-01"), region: .unitedStates, nearBorder: false, place: chicago),
                      QueuedFix(day: d("2027-05-02"), region: .unitedStates, nearBorder: false, place: milwaukee)]
        XCTAssertTrue(LocationProcessor.process(&data, trips: &trips).isEmpty)
        XCTAssertEqual(data.places.home, chicago)
        XCTAssertEqual(data.places.stay?.arrived, d("2027-05-02"))
        XCTAssertTrue(data.queue.isEmpty)
    }

    func testTripEventsAndAbroadEndsStay() {
        var data = LocationData(mode: .background)
        data.places.home = chicago
        var trips: [Trip] = []
        data.queue = [QueuedFix(day: d("2027-05-01"), region: .unitedStates, nearBorder: false, place: milwaukee),
                      QueuedFix(day: d("2027-05-03"), region: .abroad, nearBorder: false, place: nil)]
        let events = LocationProcessor.process(&data, trips: &trips)
        XCTAssertEqual(events.count, 1)
        XCTAssertNil(data.places.stay)
        XCTAssertEqual(trips.first?.departed, d("2027-05-01"))
    }

    func testSetHomeOnNextFix() {
        var data = LocationData(mode: .whenInUse, setHomeOnNextFix: true)
        data.places.home = chicago
        var trips: [Trip] = []
        data.queue = [QueuedFix(day: d("2027-06-01"), region: .unitedStates, nearBorder: false, place: milwaukee)]
        _ = LocationProcessor.process(&data, trips: &trips)
        XCTAssertEqual(data.places.home, milwaukee)
        XCTAssertFalse(data.setHomeOnNextFix)
    }

    func testLateOlderReadingsAreIgnored() {
        // Home at 18:00, then a visit's departure stamped 09:00 abroad that day is delivered late: no trip.
        let morning = Date(timeIntervalSince1970: 1_809_000_000), evening = morning.addingTimeInterval(9 * 3600)
        var data = LocationData(mode: .background)
        data.travel = TravelState(lastUSDay: d("2027-05-01"), confirmed: .unitedStates)
        var trips: [Trip] = []
        data.queue = [QueuedFix(day: d("2027-05-10"), region: .unitedStates, nearBorder: false, place: chicago, at: evening)]
        _ = LocationProcessor.process(&data, trips: &trips)
        data.queue = [QueuedFix(day: d("2027-05-10"), region: .abroad, nearBorder: false, place: nil, at: morning)]
        XCTAssertTrue(LocationProcessor.process(&data, trips: &trips).isEmpty)
        XCTAssertTrue(trips.isEmpty)
        // In one batch, readings are applied oldest first: abroad 09:00, home 18:00 → a same-day trip, dropped.
        var data2 = LocationData(mode: .background)
        data2.travel = TravelState(lastUSDay: d("2027-05-09"), confirmed: .unitedStates)
        data2.queue = [QueuedFix(day: d("2027-05-10"), region: .unitedStates, nearBorder: false, place: chicago, at: evening),
                       QueuedFix(day: d("2027-05-10"), region: .abroad, nearBorder: false, place: nil, at: morning)]
        _ = LocationProcessor.process(&data2, trips: &trips)
        XCTAssertEqual(data2.travel.confirmed, .unitedStates)
        XCTAssertEqual(trips.first?.returned, d("2027-05-10"))
    }

    func testDeleteHistoryKeepsModeAndTypedTrips() {
        var data = LocationData(mode: .background)
        data.places.home = chicago
        data.places.declined = [milwaukee]
        data.travel.lastUSDay = d("2027-01-01")
        var trips = [Trip(departed: d("2027-01-01"), returned: d("2027-01-09")),
                     Trip(departed: d("2027-02-01"), returned: d("2027-02-09"), detected: true)]
        LocationProcessor.deleteHistory(&data, trips: &trips, alsoDetectedTrips: false)
        XCTAssertEqual(data, LocationData(mode: .background))
        XCTAssertEqual(trips.count, 2)
        LocationProcessor.deleteHistory(&data, trips: &trips, alsoDetectedTrips: true)
        XCTAssertEqual(trips.count, 1)
        XCTAssertNil(trips[0].detected)
    }
}
