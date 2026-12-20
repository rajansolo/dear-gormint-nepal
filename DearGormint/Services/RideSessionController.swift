import Combine
import CoreLocation
import Foundation
import UIKit

enum RideSessionState: Equatable {
    case idle
    case preparing
    case recording
    case stopping
}

@MainActor
final class RideSessionController: ObservableObject {
    @Published private(set) var state: RideSessionState = .idle
    @Published private(set) var elapsedTime: TimeInterval = 0
    @Published private(set) var distanceMeters = 0.0
    @Published private(set) var events: [ImpactEvent] = []
    @Published private(set) var estimatedSampleRate = 0.0
    @Published private(set) var latestVerticalAcceleration = 0.0
    @Published private(set) var locationAccuracy: Double?
    @Published private(set) var isCalibrating = false
    @Published private(set) var locationStatusText = "Location not started"
    @Published private(set) var errorMessage: String?
    @Published private(set) var activeHotspotAlert: HotspotProximityAlerter.Alert?
    @Published private(set) var watchedHotspotCount = 0

    private let store: RideStore
    private let processingQueue: DispatchQueue
    private let motionRecorder: MotionRecorder
    private let locationRecorder = LocationRecorder()
    private var processingContext: RideProcessingContext?
    private var proximityAlerter: HotspotProximityAlerter?
    private let voiceAlerter = HotspotVoiceAlerter()
    private var alertDismissTask: Task<Void, Never>?

    init(store: RideStore) {
        self.store = store
        let queue = DispatchQueue(label: "in.deargormint.ride-processing", qos: .userInitiated)
        processingQueue = queue
        motionRecorder = MotionRecorder(callbackQueue: queue)
    }

    var isPresentingRecorder: Bool {
        state != .idle
    }

    var protestTotal: Int {
        ProtestRateCard.current.total(for: events)
    }

    func startRide() {
        guard state == .idle else { return }
        guard motionRecorder.isAvailable else {
            errorMessage = MotionRecorderError.unavailable.localizedDescription
            return
        }

        state = .preparing
        resetLiveValues()
        startHotspotWarnings()

        let rideID = UUID()
        let startedAt = Date()
        let startedAtUptime = ProcessInfo.processInfo.systemUptime

        let context: RideProcessingContext
        do {
            context = try RideProcessingContext(
                rideID: rideID,
                startedAt: startedAt,
                startedAtUptime: startedAtUptime
            )
        } catch {
            state = .idle
            errorMessage = "Could not create the ride recording: \(error.localizedDescription)"
            return
        }

        processingContext = context
        UIApplication.shared.isIdleTimerDisabled = true

        let processingQueue = processingQueue
        locationRecorder.start { [weak self, context] location in
            self?.checkHotspots(near: location)
            processingQueue.async {
                let snapshot = context.ingest(location: location)
                guard let snapshot else { return }
                Task { @MainActor [weak self] in
                    self?.apply(snapshot)
                }
            }
        } onStatus: { [weak self] status in
            self?.apply(locationStatus: status)
        }

        do {
            try motionRecorder.start(startedAtUptime: startedAtUptime) { [weak self, context] sample in
                let snapshot = context.ingest(motion: sample)
                guard let snapshot else { return }
                Task { @MainActor [weak self] in
                    self?.apply(snapshot)
                }
            }
            state = .recording
        } catch {
            locationRecorder.stop()
            stopHotspotWarnings()
            context.cancel()
            processingContext = nil
            UIApplication.shared.isIdleTimerDisabled = false
            state = .idle
            errorMessage = error.localizedDescription
        }
    }

    func stopRide() {
        guard state == .recording, let context = processingContext else { return }
        state = .stopping
        motionRecorder.stop()
        locationRecorder.stop()
        stopHotspotWarnings()
        UIApplication.shared.isIdleTimerDisabled = false

        let endedAt = Date()
        processingQueue.async { [weak self, context] in
            let result = context.finish(endedAt: endedAt)
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.processingContext = nil
                self.store.add(result.ride)
                self.state = .idle
                if let warning = result.warning {
                    self.errorMessage = warning
                }
            }
        }
    }

    func clearError() {
        errorMessage = nil
    }

    private func startHotspotWarnings() {
        guard HotspotSettings.warningsEnabled else {
            proximityAlerter = nil
            watchedHotspotCount = 0
            return
        }
        let alerter = HotspotProximityAlerter(hotspots: store.hotspots.filter(\.isWarnable))
        proximityAlerter = alerter
        watchedHotspotCount = alerter.watchedCount
    }

    private func stopHotspotWarnings() {
        proximityAlerter = nil
        alertDismissTask?.cancel()
        alertDismissTask = nil
        activeHotspotAlert = nil
        voiceAlerter.stop()
    }

    private func checkHotspots(near location: CLLocation) {
        guard var alerter = proximityAlerter else { return }
        let alert = alerter.update(
            coordinate: location.coordinate,
            speedMetersPerSecond: location.speed >= 0 ? location.speed : nil,
            course: location.course >= 0 ? location.course : nil,
            horizontalAccuracy: location.horizontalAccuracy
        )
        proximityAlerter = alerter
        guard let alert else { return }

        activeHotspotAlert = alert
        voiceAlerter.announce(alert)
        alertDismissTask?.cancel()
        alertDismissTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(8))
            guard !Task.isCancelled else { return }
            self?.activeHotspotAlert = nil
        }
    }

    private func resetLiveValues() {
        elapsedTime = 0
        distanceMeters = 0
        events = []
        estimatedSampleRate = 0
        latestVerticalAcceleration = 0
        locationAccuracy = nil
        isCalibrating = true
        locationStatusText = "Waiting for GPS permission"
        errorMessage = nil
    }

    private func apply(_ snapshot: LiveRideSnapshot) {
        elapsedTime = snapshot.elapsedTime
        distanceMeters = snapshot.distanceMeters
        events = snapshot.events
        estimatedSampleRate = snapshot.estimatedSampleRate
        latestVerticalAcceleration = snapshot.latestVerticalAcceleration
        locationAccuracy = snapshot.locationAccuracy
        isCalibrating = snapshot.isCalibrating
    }

    private func apply(locationStatus: LocationRecorder.Status) {
        locationStatusText = switch locationStatus {
        case .waitingForPermission:
            "Waiting for location permission"
        case .recording:
            "GPS recording"
        case .denied:
            "GPS denied — motion only"
        case .unavailable(let message):
            "GPS unavailable: \(message)"
        }
    }
}

private struct RideFinishResult {
    let ride: RideSummary
    let warning: String?
}

// All mutable access is serialized on RideSessionController.processingQueue.
private final class RideProcessingContext: @unchecked Sendable {
    private let rideID: UUID
    private let startedAt: Date
    private let startedAtUptime: TimeInterval
    private let writer: RideDataWriter
    private var detector = ImpactDetector()
    private var latestLocation: LocationSample?
    private var lastDistanceLocation: LocationSample?
    private var lastRouteLocation: LocationSample?
    private var lastMotionElapsedTime = 0.0
    private var lastSnapshotTime = -Double.infinity
    private var distanceMeters = 0.0
    private var events: [ImpactEvent] = []
    private var route: [LocationSample] = []
    private var motionSampleCount = 0
    private var locationSampleCount = 0
    private var writeWarning: String?

    init(rideID: UUID, startedAt: Date, startedAtUptime: TimeInterval) throws {
        self.rideID = rideID
        self.startedAt = startedAt
        self.startedAtUptime = startedAtUptime
        writer = try RideDataWriter(rideID: rideID)
    }

    func ingest(motion sample: MotionSample) -> LiveRideSnapshot? {
        motionSampleCount += 1
        lastMotionElapsedTime = sample.elapsedTime

        do {
            try writer.append(sample)
        } catch {
            captureWriteWarning(error)
        }

        if let event = detector.process(sample: sample, nearestLocation: latestLocation) {
            events.append(event)
        }

        let shouldPublish =
            sample.elapsedTime - lastSnapshotTime >= 0.2
            || events.last?.elapsedTime == sample.elapsedTime
        guard shouldPublish else { return nil }
        lastSnapshotTime = sample.elapsedTime
        return snapshot(latestVerticalAcceleration: sample.verticalAcceleration)
    }

    func ingest(location: CLLocation) -> LiveRideSnapshot? {
        let elapsedTime = max(0, location.timestamp.timeIntervalSince(startedAt))
        let sample = LocationSample(
            elapsedTime: elapsedTime,
            latitude: location.coordinate.latitude,
            longitude: location.coordinate.longitude,
            altitude: location.altitude,
            horizontalAccuracy: location.horizontalAccuracy,
            speedMetersPerSecond: location.speed >= 0 ? location.speed : nil,
            course: location.course >= 0 ? location.course : nil
        )
        latestLocation = sample
        locationSampleCount += 1

        do {
            try writer.append(sample)
        } catch {
            captureWriteWarning(error)
        }

        if sample.horizontalAccuracy <= 50 {
            if let previous = lastDistanceLocation {
                let previousLocation = CLLocation(
                    latitude: previous.latitude,
                    longitude: previous.longitude
                )
                let currentLocation = CLLocation(
                    latitude: sample.latitude,
                    longitude: sample.longitude
                )
                let increment = currentLocation.distance(from: previousLocation)
                if increment >= 1, increment <= 200 {
                    distanceMeters += increment
                }
            }
            lastDistanceLocation = sample
        }

        if shouldAppendRoutePoint(sample) {
            route.append(sample)
            lastRouteLocation = sample
        }

        return nil
    }

    func finish(endedAt: Date) -> RideFinishResult {
        do {
            try writer.finish()
        } catch {
            captureWriteWarning(error)
        }

        let duration = max(lastMotionElapsedTime, endedAt.timeIntervalSince(startedAt))
        let ride = RideSummary(
            id: rideID,
            startedAt: startedAt,
            endedAt: endedAt,
            duration: duration,
            distanceMeters: distanceMeters,
            events: events,
            route: route,
            motionSampleCount: motionSampleCount,
            locationSampleCount: locationSampleCount,
            motionCSVRelativePath: writer.motionCSVRelativePath,
            locationCSVRelativePath: writer.locationCSVRelativePath,
            detectorVersion: DetectionConfiguration.motorcyclePrototype.version
        )
        return RideFinishResult(ride: ride, warning: writeWarning)
    }

    func cancel() {
        try? writer.finish()
    }

    private func snapshot(latestVerticalAcceleration: Double) -> LiveRideSnapshot {
        LiveRideSnapshot(
            elapsedTime: lastMotionElapsedTime,
            distanceMeters: distanceMeters,
            events: events,
            motionSampleCount: motionSampleCount,
            estimatedSampleRate: lastMotionElapsedTime > 0
                ? Double(motionSampleCount) / lastMotionElapsedTime
                : 0,
            latestVerticalAcceleration: latestVerticalAcceleration,
            locationAccuracy: latestLocation?.horizontalAccuracy,
            isCalibrating: lastMotionElapsedTime
                < DetectionConfiguration.motorcyclePrototype.calibrationDuration
        )
    }

    private func shouldAppendRoutePoint(_ sample: LocationSample) -> Bool {
        guard let lastRouteLocation else { return true }
        if sample.elapsedTime - lastRouteLocation.elapsedTime >= 2 { return true }

        let previous = CLLocation(
            latitude: lastRouteLocation.latitude,
            longitude: lastRouteLocation.longitude
        )
        let current = CLLocation(latitude: sample.latitude, longitude: sample.longitude)
        return current.distance(from: previous) >= 10
    }

    private func captureWriteWarning(_ error: Error) {
        guard writeWarning == nil else { return }
        writeWarning = "The ride was saved, but raw CSV export may be incomplete: \(error.localizedDescription)"
    }
}
