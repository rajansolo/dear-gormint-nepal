import SwiftUI

struct RecordingView: View {
    @ObservedObject var session: RideSessionController
    @State private var isShowingStopConfirmation = false

    var body: some View {
        ZStack {
            Color.receiptCanvas.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: DearGormintLayout.sectionSpacing) {
                    recordingHeader
                    if let alert = session.activeHotspotAlert {
                        HotspotAlertBanner(alert: alert)
                            .transition(.move(edge: .top).combined(with: .opacity))
                    }
                    total
                    primaryMetrics
                    sensorHealth
                    recentImpacts
                }
                .padding(DearGormintLayout.screenInset)
                .animation(.easeOut(duration: 0.25), value: session.activeHotspotAlert)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                VStack(spacing: 8) {
                    stopButton
                    Text("Use the phone only when stopped.")
                        .font(.plex(.footnote))
                        .foregroundStyle(.secondary)
                }
                .padding(DearGormintLayout.screenInset)
                .background(Color.receiptPaper)
            }

            if session.state == .stopping {
                Color.black.opacity(0.7).ignoresSafeArea()
                ProgressView("Saving ride…")
                    .tint(.receiptInk)
                    .foregroundStyle(Color.receiptInk)
                    .padding(24)
                    .background(Color.receiptPaper, in: .rect(cornerRadius: DearGormintLayout.cardRadius))
                    .accessibilityAddTraits(.isModal)
            }
        }
        .foregroundStyle(Color.receiptInk)
        .statusBarHidden()
        .confirmationDialog(
            "Stop and save this ride?",
            isPresented: $isShowingStopConfirmation,
            titleVisibility: .visible
        ) {
            Button("Stop Ride", role: .destructive) {
                session.stopRide()
            }
            Button("Keep Recording", role: .cancel) {}
        }
    }

    private var recordingHeader: some View {
        HStack {
            HStack(spacing: 8) {
                Circle()
                    .fill(.red)
                    .frame(width: 10, height: 10)
                    .accessibilityHidden(true)
                Text(session.isCalibrating ? "CALIBRATING" : "RECORDING")
                    .font(.plex(.caption, .bold))
                    .tracking(1.2)
            }
            Spacer()
            Text(DearGormintFormat.duration(session.elapsedTime))
                .font(.plex(.headline, .medium)).monospacedDigit()
        }
    }

    private var total: some View {
        VStack(alignment: .leading, spacing: DearGormintLayout.itemSpacing) {
            ImpactCost(title: "The bump bill", amount: session.protestTotal)
            Text("My lower back is also keeping count.")
                .font(.plex(.footnote))
                .foregroundStyle(.secondary)
        }
        .deargormintCard()
    }

    private var primaryMetrics: some View {
        MetricGroup {
            MetricTile(title: "Distance", value: DearGormintFormat.distance(session.distanceMeters))
            MetricTile(title: "Jhatkas", value: "\(session.events.count)")
        }
    }

    private var sensorHealth: some View {
        VStack(alignment: .leading, spacing: DearGormintLayout.itemSpacing) {
            HStack {
                Label("Sensor health", systemImage: "waveform.path.ecg")
                    .font(.plex(.subheadline, .medium))
                Spacer()
                Text("\(Int(session.estimatedSampleRate.rounded())) Hz")
                    .font(.plex(.subheadline)).monospacedDigit()
                    .foregroundStyle(sampleRateColor)
            }

            ProgressView(value: min(abs(session.latestVerticalAcceleration) / 15, 1))
                .tint(.receiptInk)

            HStack {
                Text(session.locationStatusText)
                Spacer()
                if let accuracy = session.locationAccuracy {
                    Text("±\(Int(accuracy.rounded())) m")
                }
            }
            .font(.plex(.caption))
            .foregroundStyle(.secondary)

            if session.watchedHotspotCount > 0 {
                Label(
                    "Watching \(session.watchedHotspotCount) known pothole spot\(session.watchedHotspotCount == 1 ? "" : "s")",
                    systemImage: "speaker.wave.2"
                )
                .font(.plex(.caption))
                .foregroundStyle(.secondary)
            }

            if session.isCalibrating {
                Text("Stay still for 3 seconds. Idling is fine.")
                    .font(.plex(.caption))
                    .foregroundStyle(Color.receiptInk)
            }
        }
        .deargormintCard()
    }

    @ViewBuilder
    private var recentImpacts: some View {
        if !session.events.isEmpty {
            VStack(alignment: .leading, spacing: DearGormintLayout.itemSpacing) {
                Text("Recent jhatkas")
                    .font(.plex(.headline, .medium))
                ForEach(session.events.suffix(3).reversed()) { event in
                    ImpactRow(event: event)
                        .deargormintCard()
                }
            }
        }
    }

    private var stopButton: some View {
        Button {
            isShowingStopConfirmation = true
        } label: {
            Label("Stop Ride", systemImage: "stop.fill")
                .font(.plex(.headline, .medium))
                .frame(maxWidth: .infinity)
                .frame(minHeight: 44)
        }
        .buttonStyle(.borderedProminent)
        .tint(.receiptInk)
        .foregroundStyle(.white)
        .disabled(session.state != .recording)
    }

    private var sampleRateColor: Color {
        switch session.estimatedSampleRate {
        case 90...110: .receiptInk
        case 70..<90, 110...130: .receiptMuted
        default: .red
        }
    }
}

private struct HotspotAlertBanner: View {
    let alert: HotspotProximityAlerter.Alert

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.plex(.title2, .bold))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(alert.severity == .catastrophic ? "Severe pothole ahead" : "Pothole ahead")
                    .font(.plex(.headline, .bold))
                Text("\(alert.roundedDistance) m · hit on \(alert.rideCount) ride\(alert.rideCount == 1 ? "" : "s")")
                    .font(.plex(.subheadline))
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(.white)
        .padding(DearGormintLayout.screenInset)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(alert.severity.tint, in: .rect(cornerRadius: DearGormintLayout.cardRadius))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.updatesFrequently)
    }
}
