import CoreLocation
import XCTest
@testable import DearGormint

final class HotspotTests: XCTestCase {
    private let base = NepalDefaults.kathmandu

    // MARK: Clustering

    func testSameSpotAcrossThreeRidesBecomesOneConfirmedHotspot() {
        let rides = (0..<3).map { index in
            makeRide(daysAgo: 3 - index, events: [
                makeEvent(.major, at: offset(base, northMeters: Double(index) * 4, eastMeters: 3))
            ])
        }

        let hotspots = HotspotClusterer.hotspots(from: rides)

        XCTAssertEqual(hotspots.count, 1)
        XCTAssertEqual(hotspots[0].hitCount, 3)
        XCTAssertEqual(hotspots[0].rideCount, 3)
        XCTAssertEqual(hotspots[0].status, .confirmed)
        XCTAssertTrue(hotspots[0].isWarnable)
    }

    func testDistantJoltsStaySeparateAndMissingGPSIsIgnored() {
        let ride = makeRide(daysAgo: 1, events: [
            makeEvent(.minor, at: base),
            makeEvent(.catastrophic, at: offset(base, northMeters: 200)),
            makeEvent(.major, at: nil)
        ])

        let hotspots = HotspotClusterer.hotspots(from: [ride])

        XCTAssertEqual(hotspots.count, 2)
        XCTAssertEqual(hotspots.map(\.status), [.single, .single])
        // Severe beats minor when ride counts tie.
        XCTAssertEqual(hotspots.first?.worstSeverity, .catastrophic)
        XCTAssertTrue(hotspots[0].isWarnable, "A severe spot warns even after one ride")
        XCTAssertFalse(hotspots[1].isWarnable, "A one-off minor bump does not warn")
    }

    func testRepeatedHitsOnOneRideDoNotCountAsSeparateRides() {
        let ride = makeRide(daysAgo: 1, events: [
            makeEvent(.major, at: base),
            makeEvent(.major, at: offset(base, northMeters: 5))
        ])

        let hotspot = HotspotClusterer.hotspots(from: [ride]).first

        XCTAssertEqual(hotspot?.hitCount, 2)
        XCTAssertEqual(hotspot?.rideCount, 1)
        XCTAssertEqual(hotspot?.status, .single)
    }

    // MARK: Warnings while riding

    func testWarnsOnceForSpotAheadThenRearmsAfterLeaving() {
        let spot = makeHotspot(at: offset(base, northMeters: 80))
        var alerter = HotspotProximityAlerter(hotspots: [spot])

        let first = alerter.update(coordinate: base, speedMetersPerSecond: 12, course: 0, horizontalAccuracy: 5)
        XCTAssertEqual(first?.hotspotID, spot.id)
        XCTAssertEqual(first?.roundedDistance, 80)
        XCTAssertEqual(first?.spokenText, "Pothole ahead, 80 meters")

        let again = alerter.update(
            coordinate: offset(base, northMeters: 20), speedMetersPerSecond: 12, course: 0, horizontalAccuracy: 5
        )
        XCTAssertNil(again, "Same spot must not warn twice in a row")

        // Ride 400 m away, then come back towards it.
        _ = alerter.update(
            coordinate: offset(base, northMeters: 480), speedMetersPerSecond: 12, course: 0, horizontalAccuracy: 5
        )
        let comingBack = alerter.update(
            coordinate: offset(base, northMeters: 160), speedMetersPerSecond: 12, course: 180, horizontalAccuracy: 5
        )
        XCTAssertEqual(comingBack?.hotspotID, spot.id)
    }

    func testIgnoresSpotsBehindTooFarSlowOrWithBadGPS() {
        let spot = makeHotspot(at: offset(base, northMeters: 80))

        var behind = HotspotProximityAlerter(hotspots: [spot])
        XCTAssertNil(behind.update(coordinate: base, speedMetersPerSecond: 10, course: 180, horizontalAccuracy: 5))

        var slow = HotspotProximityAlerter(hotspots: [spot])
        XCTAssertNil(slow.update(coordinate: base, speedMetersPerSecond: 1, course: 0, horizontalAccuracy: 5))

        var badGPS = HotspotProximityAlerter(hotspots: [spot])
        XCTAssertNil(badGPS.update(coordinate: base, speedMetersPerSecond: 10, course: 0, horizontalAccuracy: 60))

        var noCourse = HotspotProximityAlerter(hotspots: [spot])
        XCTAssertNil(noCourse.update(coordinate: base, speedMetersPerSecond: 10, course: nil, horizontalAccuracy: 5))

        let far = makeHotspot(at: offset(base, northMeters: 400))
        var tooFar = HotspotProximityAlerter(hotspots: [far])
        XCTAssertNil(tooFar.update(coordinate: base, speedMetersPerSecond: 10, course: 0, horizontalAccuracy: 5))
    }

    func testPicksNearestSpotAhead() {
        let near = makeHotspot(at: offset(base, northMeters: 60))
        let farther = makeHotspot(at: offset(base, northMeters: 110))
        var alerter = HotspotProximityAlerter(hotspots: [farther, near])

        let alert = alerter.update(coordinate: base, speedMetersPerSecond: 15, course: 0, horizontalAccuracy: 5)

        XCTAssertEqual(alert?.hotspotID, near.id)
    }

    // MARK: Hello Sarkar complaint

    func testComplaintListsSeriousSpotsWithMapLinksInBothLanguages() {
        let ride = makeRide(daysAgo: 1, events: [
            makeEvent(.catastrophic, at: base),
            makeEvent(.minor, at: offset(base, northMeters: 300)),
            makeEvent(.major, at: nil)
        ])
        let complaint = HelloSarkarComplaint(ride: ride, hotspots: HotspotClusterer.hotspots(from: [ride]))

        XCTAssertEqual(complaint.locations.count, 1, "One-off minor bumps are left out when serious spots exist")
        XCTAssertTrue(complaint.text.contains("विषय: सडकका खाल्डाहरू मर्मत गरिदिने सम्बन्धमा।"))
        XCTAssertTrue(complaint.text.contains("Subject: Request to repair potholes"))
        XCTAssertTrue(complaint.text.contains("https://maps.google.com/?q=27.71720,85.32400"))
        XCTAssertTrue(complaint.text.contains(ride.reportID))
        XCTAssertFalse(complaint.pdfFileName.contains("/"))
    }

    func testComplaintIgnoresOtherRidesSpots() {
        let thisRide = makeRide(daysAgo: 1, events: [])
        let otherRide = makeRide(daysAgo: 2, events: [makeEvent(.catastrophic, at: base)])
        let complaint = HelloSarkarComplaint(
            ride: thisRide,
            hotspots: HotspotClusterer.hotspots(from: [thisRide, otherRide])
        )

        XCTAssertTrue(complaint.locations.isEmpty)
    }

    // MARK: Fixtures

    private func offset(
        _ coordinate: CLLocationCoordinate2D,
        northMeters: Double = 0,
        eastMeters: Double = 0
    ) -> CLLocationCoordinate2D {
        let metersPerDegreeLatitude = 111_320.0
        let metersPerDegreeLongitude = metersPerDegreeLatitude * cos(coordinate.latitude * .pi / 180)
        return CLLocationCoordinate2D(
            latitude: coordinate.latitude + northMeters / metersPerDegreeLatitude,
            longitude: coordinate.longitude + eastMeters / metersPerDegreeLongitude
        )
    }

    private func makeEvent(_ severity: ImpactSeverity, at coordinate: CLLocationCoordinate2D?) -> ImpactEvent {
        ImpactEvent(
            id: UUID(),
            elapsedTime: 60,
            severity: severity,
            impactScore: 60,
            verticalAcceleration: 10,
            verticalJerk: 100,
            latitude: coordinate?.latitude,
            longitude: coordinate?.longitude,
            speedMetersPerSecond: 8,
            detectorVersion: "test"
        )
    }

    private func makeRide(daysAgo: Int, events: [ImpactEvent]) -> RideSummary {
        let start = Date(timeIntervalSince1970: 1_800_000_000).addingTimeInterval(-Double(daysAgo) * 86_400)
        return RideSummary(
            id: UUID(),
            startedAt: start,
            endedAt: start.addingTimeInterval(1_200),
            duration: 1_200,
            distanceMeters: 8_000,
            events: events,
            route: [],
            motionSampleCount: 0,
            locationSampleCount: 0,
            motionCSVRelativePath: "",
            locationCSVRelativePath: "",
            detectorVersion: "test"
        )
    }

    private func makeHotspot(at coordinate: CLLocationCoordinate2D) -> PotholeHotspot {
        PotholeHotspot(
            id: UUID(),
            latitude: coordinate.latitude,
            longitude: coordinate.longitude,
            hitCount: 3,
            rideIDs: [UUID(), UUID()],
            worstSeverity: .major,
            lastHitAt: Date()
        )
    }
}
