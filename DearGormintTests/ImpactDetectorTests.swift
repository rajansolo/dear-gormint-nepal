import XCTest
@testable import DearGormint

final class ImpactDetectorTests: XCTestCase {
    func testDetectorIgnoresCalibrationAndDetectsSharpMovingImpact() {
        var detector = ImpactDetector()
        var detectedEvent: ImpactEvent?

        for index in 0..<400 {
            let elapsed = Double(index) / 100
            let baseline = MotionSample.fixture(
                elapsedTime: elapsed,
                verticalAcceleration: index.isMultiple(of: 2) ? 0.18 : -0.18
            )
            XCTAssertNil(detector.process(sample: baseline, nearestLocation: .moving(elapsed)))
        }

        let impactValues = [0.2, 24.0, -20.0, 2.0]
        for (index, value) in impactValues.enumerated() {
            let elapsed = 4.0 + Double(index) / 100
            let event = detector.process(
                sample: .fixture(elapsedTime: elapsed, verticalAcceleration: value),
                nearestLocation: .moving(elapsed)
            )
            detectedEvent = detectedEvent ?? event
        }

        XCTAssertNotNil(detectedEvent)
        XCTAssertGreaterThanOrEqual(detectedEvent?.impactScore ?? 0, 1)
        XCTAssertEqual(detectedEvent?.detectorVersion, "motorcycle-rule-v0.1")
    }

    func testDetectorSuppressesKnownStationaryImpact() {
        var detector = ImpactDetector()
        var detectedEvent: ImpactEvent?

        for index in 0..<400 {
            let elapsed = Double(index) / 100
            _ = detector.process(
                sample: .fixture(elapsedTime: elapsed, verticalAcceleration: 0.1),
                nearestLocation: .stationary(elapsed)
            )
        }

        for (index, value) in [0.0, 24.0, -20.0].enumerated() {
            let elapsed = 4.0 + Double(index) / 100
            detectedEvent = detectedEvent ?? detector.process(
                sample: .fixture(elapsedTime: elapsed, verticalAcceleration: value),
                nearestLocation: .stationary(elapsed)
            )
        }

        XCTAssertNil(detectedEvent)
    }

    func testRateCardUsesOneDeterministicCalculation() {
        let events = [
            ImpactEvent.fixture(.minor),
            ImpactEvent.fixture(.major),
            ImpactEvent.fixture(.catastrophic)
        ]

        XCTAssertEqual(
            ProtestRateCard.current.total(for: events),
            16 + 80 + 320 + 400
        )
    }
}

private extension MotionSample {
    static func fixture(elapsedTime: TimeInterval, verticalAcceleration: Double) -> MotionSample {
        MotionSample(
            elapsedTime: elapsedTime,
            userAccelerationX: 0,
            userAccelerationY: 0,
            userAccelerationZ: 0,
            gravityX: 0,
            gravityY: 0,
            gravityZ: -1,
            rotationX: 0,
            rotationY: 0,
            rotationZ: 0,
            pitch: 0,
            roll: 0,
            yaw: 0,
            verticalAcceleration: verticalAcceleration
        )
    }
}

private extension LocationSample {
    static func moving(_ elapsedTime: TimeInterval) -> LocationSample {
        fixture(elapsedTime: elapsedTime, speed: 8)
    }

    static func stationary(_ elapsedTime: TimeInterval) -> LocationSample {
        fixture(elapsedTime: elapsedTime, speed: 0)
    }

    static func fixture(elapsedTime: TimeInterval, speed: Double) -> LocationSample {
        LocationSample(
            elapsedTime: elapsedTime,
            latitude: 12.9716,
            longitude: 77.5946,
            altitude: 900,
            horizontalAccuracy: 5,
            speedMetersPerSecond: speed,
            course: 0
        )
    }
}

private extension ImpactEvent {
    static func fixture(_ severity: ImpactSeverity) -> ImpactEvent {
        ImpactEvent(
            id: UUID(),
            elapsedTime: 5,
            severity: severity,
            impactScore: 60,
            verticalAcceleration: 10,
            verticalJerk: 100,
            latitude: nil,
            longitude: nil,
            speedMetersPerSecond: nil,
            detectorVersion: "test"
        )
    }
}
