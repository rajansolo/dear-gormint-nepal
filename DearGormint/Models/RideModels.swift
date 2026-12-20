import CoreLocation
import Foundation

enum ImpactSeverity: String, Codable, CaseIterable, Hashable, Sendable {
    case minor
    case major
    case catastrophic

    var title: String {
        switch self {
        case .minor: "Minor"
        case .major: "Major"
        case .catastrophic: "Severe"
        }
    }

    var systemImage: String {
        switch self {
        case .minor: "waveform.path"
        case .major: "exclamationmark.triangle.fill"
        case .catastrophic: "bolt.trianglebadge.exclamationmark.fill"
        }
    }
}

struct MotionSample: Codable, Hashable, Sendable {
    let elapsedTime: TimeInterval
    let userAccelerationX: Double
    let userAccelerationY: Double
    let userAccelerationZ: Double
    let gravityX: Double
    let gravityY: Double
    let gravityZ: Double
    let rotationX: Double
    let rotationY: Double
    let rotationZ: Double
    let pitch: Double
    let roll: Double
    let yaw: Double
    let verticalAcceleration: Double
}

struct LocationSample: Codable, Hashable, Sendable {
    let elapsedTime: TimeInterval
    let latitude: Double
    let longitude: Double
    let altitude: Double
    let horizontalAccuracy: Double
    let speedMetersPerSecond: Double?
    let course: Double?

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
}

struct ImpactEvent: Identifiable, Codable, Hashable, Sendable {
    let id: UUID
    let elapsedTime: TimeInterval
    let severity: ImpactSeverity
    let impactScore: Int
    let verticalAcceleration: Double
    let verticalJerk: Double
    let latitude: Double?
    let longitude: Double?
    let speedMetersPerSecond: Double?
    let detectorVersion: String

    var coordinate: CLLocationCoordinate2D? {
        guard let latitude, let longitude else { return nil }
        return CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
}

struct RideSummary: Identifiable, Codable, Hashable, Sendable {
    let id: UUID
    let startedAt: Date
    let endedAt: Date
    let duration: TimeInterval
    let distanceMeters: Double
    let events: [ImpactEvent]
    let route: [LocationSample]
    let motionSampleCount: Int
    let locationSampleCount: Int
    let motionCSVRelativePath: String
    let locationCSVRelativePath: String
    let detectorVersion: String

    var protestTotal: Int {
        ProtestRateCard.current.total(for: events)
    }

    var minorCount: Int {
        events.count { $0.severity == .minor }
    }

    var majorCount: Int {
        events.count { $0.severity == .major }
    }

    var catastrophicCount: Int {
        events.count { $0.severity == .catastrophic }
    }
}

struct LiveRideSnapshot: Sendable {
    let elapsedTime: TimeInterval
    let distanceMeters: Double
    let events: [ImpactEvent]
    let motionSampleCount: Int
    let estimatedSampleRate: Double
    let latestVerticalAcceleration: Double
    let locationAccuracy: Double?
    let isCalibrating: Bool
}

struct ProtestRateCard: Sendable {
    static let current = ProtestRateCard()

    let minorAmount = 16
    let majorAmount = 80
    let catastrophicAmount = 320
    let riderDiscomfortSurcharge = 400

    func amount(for severity: ImpactSeverity) -> Int {
        switch severity {
        case .minor: minorAmount
        case .major: majorAmount
        case .catastrophic: catastrophicAmount
        }
    }

    func total(for events: [ImpactEvent]) -> Int {
        let impactTotal = events.reduce(into: 0) { result, event in
            result += amount(for: event.severity)
        }
        let hasSeriousImpact = events.contains {
            $0.severity == .major || $0.severity == .catastrophic
        }
        return impactTotal + (hasSeriousImpact ? riderDiscomfortSurcharge : 0)
    }
}
