import CoreLocation
import Foundation

/// Fallback map centre when there is nothing to show yet.
enum NepalDefaults {
    static let kathmandu = CLLocationCoordinate2D(latitude: 27.7172, longitude: 85.3240)
}

enum Geo {
    private static let earthRadiusMeters = 6_371_000.0

    /// Great-circle distance in meters.
    static func distance(_ a: CLLocationCoordinate2D, _ b: CLLocationCoordinate2D) -> Double {
        let lat1 = a.latitude * .pi / 180
        let lat2 = b.latitude * .pi / 180
        let deltaLat = (b.latitude - a.latitude) * .pi / 180
        let deltaLon = (b.longitude - a.longitude) * .pi / 180
        let h = sin(deltaLat / 2) * sin(deltaLat / 2)
            + cos(lat1) * cos(lat2) * sin(deltaLon / 2) * sin(deltaLon / 2)
        return 2 * earthRadiusMeters * asin(min(1, sqrt(h)))
    }

    /// Initial compass bearing from `a` to `b`, in degrees 0..<360.
    static func bearing(from a: CLLocationCoordinate2D, to b: CLLocationCoordinate2D) -> Double {
        let lat1 = a.latitude * .pi / 180
        let lat2 = b.latitude * .pi / 180
        let deltaLon = (b.longitude - a.longitude) * .pi / 180
        let y = sin(deltaLon) * cos(lat2)
        let x = cos(lat1) * sin(lat2) - sin(lat1) * cos(lat2) * cos(deltaLon)
        let degrees = atan2(y, x) * 180 / .pi
        return (degrees + 360).truncatingRemainder(dividingBy: 360)
    }

    /// Smallest difference between two compass headings, 0...180.
    static func headingDifference(_ a: Double, _ b: Double) -> Double {
        let difference = abs(a - b).truncatingRemainder(dividingBy: 360)
        return difference > 180 ? 360 - difference : difference
    }
}

extension ImpactSeverity {
    var rank: Int {
        switch self {
        case .minor: 0
        case .major: 1
        case .catastrophic: 2
        }
    }
}

/// A spot where jolts were recorded, merged across every saved ride.
struct PotholeHotspot: Identifiable, Hashable, Sendable {
    enum Status: Hashable, Sendable {
        /// Hit on 3 or more separate rides.
        case confirmed
        /// Hit on 2 separate rides.
        case repeated
        /// Hit on one ride only.
        case single
    }

    static let confirmedRideCount = 3

    let id: UUID
    let latitude: Double
    let longitude: Double
    let hitCount: Int
    let rideIDs: Set<UUID>
    let worstSeverity: ImpactSeverity
    let lastHitAt: Date

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    var rideCount: Int { rideIDs.count }

    var status: Status {
        switch rideCount {
        case Self.confirmedRideCount...: .confirmed
        case 2: .repeated
        default: .single
        }
    }

    /// Worth a spoken warning: seen on more than one ride, or severe even once.
    var isWarnable: Bool {
        rideCount >= 2 || worstSeverity == .catastrophic
    }

    var googleMapsURL: URL {
        URL(string: "https://maps.google.com/?q=\(Self.coordinateText(latitude)),\(Self.coordinateText(longitude))")!
    }

    var appleMapsURL: URL {
        URL(string: "https://maps.apple.com/?ll=\(Self.coordinateText(latitude)),\(Self.coordinateText(longitude))&q=Pothole")!
    }

    static func coordinateText(_ value: Double) -> String {
        String(format: "%.5f", locale: Locale(identifier: "en_US_POSIX"), value)
    }
}

enum HotspotClusterer {
    /// Jolts closer than this are treated as the same pothole. Phone GPS is typically good to 5–15 m.
    static let mergeRadiusMeters = 25.0

    static func hotspots(
        from rides: [RideSummary],
        mergeRadius: Double = mergeRadiusMeters
    ) -> [PotholeHotspot] {
        var clusters: [Cluster] = []
        // Rough degree window to skip far clusters cheaply (1° latitude ≈ 111 km).
        let latitudeWindow = mergeRadius / 111_000 * 2

        for ride in rides.sorted(by: { $0.startedAt < $1.startedAt }) {
            for event in ride.events {
                guard let coordinate = event.coordinate else { continue }
                let hitAt = ride.startedAt.addingTimeInterval(event.elapsedTime)

                var nearestIndex: Int?
                var nearestDistance = Double.infinity
                for index in clusters.indices
                where abs(clusters[index].latitude - coordinate.latitude) <= latitudeWindow {
                    let distance = Geo.distance(clusters[index].coordinate, coordinate)
                    if distance <= mergeRadius, distance < nearestDistance {
                        nearestIndex = index
                        nearestDistance = distance
                    }
                }

                if let nearestIndex {
                    clusters[nearestIndex].add(event, rideID: ride.id, at: hitAt, coordinate: coordinate)
                } else {
                    clusters.append(Cluster(event, rideID: ride.id, at: hitAt, coordinate: coordinate))
                }
            }
        }

        return clusters.map(\.hotspot).sorted { lhs, rhs in
            if lhs.rideCount != rhs.rideCount { return lhs.rideCount > rhs.rideCount }
            if lhs.worstSeverity.rank != rhs.worstSeverity.rank {
                return lhs.worstSeverity.rank > rhs.worstSeverity.rank
            }
            return lhs.hitCount > rhs.hitCount
        }
    }

    private struct Cluster {
        let id: UUID
        var latitude: Double
        var longitude: Double
        var hitCount: Int
        var rideIDs: Set<UUID>
        var worstSeverity: ImpactSeverity
        var lastHitAt: Date

        var coordinate: CLLocationCoordinate2D {
            CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
        }

        init(_ event: ImpactEvent, rideID: UUID, at date: Date, coordinate: CLLocationCoordinate2D) {
            id = event.id
            latitude = coordinate.latitude
            longitude = coordinate.longitude
            hitCount = 1
            rideIDs = [rideID]
            worstSeverity = event.severity
            lastHitAt = date
        }

        mutating func add(_ event: ImpactEvent, rideID: UUID, at date: Date, coordinate: CLLocationCoordinate2D) {
            hitCount += 1
            // Running mean keeps the pin centred on all hits.
            latitude += (coordinate.latitude - latitude) / Double(hitCount)
            longitude += (coordinate.longitude - longitude) / Double(hitCount)
            rideIDs.insert(rideID)
            if event.severity.rank > worstSeverity.rank { worstSeverity = event.severity }
            lastHitAt = max(lastHitAt, date)
        }

        var hotspot: PotholeHotspot {
            PotholeHotspot(
                id: id,
                latitude: latitude,
                longitude: longitude,
                hitCount: hitCount,
                rideIDs: rideIDs,
                worstSeverity: worstSeverity,
                lastHitAt: lastHitAt
            )
        }
    }
}

/// Decides when to say "Pothole ahead" during a ride. Pure logic, no audio.
struct HotspotProximityAlerter {
    struct Alert: Equatable, Sendable {
        let hotspotID: UUID
        let distanceMeters: Double
        let severity: ImpactSeverity
        let rideCount: Int

        var roundedDistance: Int {
            max(10, Int((distanceMeters / 10).rounded()) * 10)
        }

        var spokenText: String {
            let kind = severity == .catastrophic ? "Severe pothole" : "Pothole"
            return "\(kind) ahead, \(roundedDistance) meters"
        }
    }

    /// Below ~11 km/h you are walking the bike or in a jam: no warnings.
    var minimumSpeed = 3.0
    /// Warn this many seconds before reaching the spot…
    var lookaheadSeconds = 8.0
    /// …but never closer than this or further than that.
    var minimumRange = 50.0
    var maximumRange = 150.0
    /// Closer than this it is too late to react.
    var tooCloseDistance = 8.0
    /// The spot must be within this angle of the direction of travel.
    var maximumHeadingDifference = 40.0
    /// Ignore poor GPS fixes.
    var maximumAccuracy = 30.0
    /// A spot can warn again once you have been this far from it.
    var rearmDistance = 300.0

    private let hotspots: [UUID: PotholeHotspot]
    private var alerted: Set<UUID> = []

    init(hotspots: [PotholeHotspot]) {
        self.hotspots = Dictionary(uniqueKeysWithValues: hotspots.map { ($0.id, $0) })
    }

    var watchedCount: Int { hotspots.count }

    mutating func update(
        coordinate: CLLocationCoordinate2D,
        speedMetersPerSecond: Double?,
        course: Double?,
        horizontalAccuracy: Double
    ) -> Alert? {
        alerted = alerted.filter { id in
            guard let hotspot = hotspots[id] else { return false }
            return Geo.distance(coordinate, hotspot.coordinate) <= rearmDistance
        }

        guard horizontalAccuracy >= 0, horizontalAccuracy <= maximumAccuracy,
              let speed = speedMetersPerSecond, speed >= minimumSpeed,
              let course, course >= 0
        else { return nil }

        let range = min(max(speed * lookaheadSeconds, minimumRange), maximumRange)
        var best: Alert?
        for hotspot in hotspots.values where !alerted.contains(hotspot.id) {
            let distance = Geo.distance(coordinate, hotspot.coordinate)
            guard distance <= range, distance >= tooCloseDistance else { continue }
            let bearing = Geo.bearing(from: coordinate, to: hotspot.coordinate)
            guard Geo.headingDifference(bearing, course) <= maximumHeadingDifference else { continue }
            if best == nil || distance < best!.distanceMeters {
                best = Alert(
                    hotspotID: hotspot.id,
                    distanceMeters: distance,
                    severity: hotspot.worstSeverity,
                    rideCount: hotspot.rideCount
                )
            }
        }

        if let best { alerted.insert(best.hotspotID) }
        return best
    }
}
