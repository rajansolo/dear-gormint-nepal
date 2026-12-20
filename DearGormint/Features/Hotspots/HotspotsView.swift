import MapKit
import SwiftUI

struct HotspotsView: View {
    @ObservedObject var store: RideStore
    @AppStorage(HotspotSettings.warningsEnabledKey) private var warningsEnabled = true
    @State private var position: MapCameraPosition = .automatic

    private static let listLimit = 25

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DearGormintLayout.sectionSpacing) {
                    header
                    if store.hotspots.isEmpty {
                        emptyState
                    } else {
                        hotspotMap
                        summary
                        hotspotList
                    }
                    warningsCard
                }
                .padding(DearGormintLayout.screenInset)
                .frame(maxWidth: 570)
                .frame(maxWidth: .infinity)
            }
            .background(Color.receiptCanvas.ignoresSafeArea())
            .foregroundStyle(Color.receiptInk)
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Dear Gormint")
                    .font(.plex(.headline, .bold))
                Text("Kathmandu")
                    .font(.plex(.caption))
                    .foregroundStyle(Color.receiptMuted)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text("Hotspots")
                    .font(.plex(.largeTitle, .medium))
                    .accessibilityAddTraits(.isHeader)
                Text("Every jhatka from every ride, on one map.")
                    .font(.plex(.subheadline))
                    .foregroundStyle(Color.receiptMuted)
            }
        }
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("No hotspots yet")
                .font(.plex(.subheadline, .medium))
            Text("Ride with GPS on. Spots you hit on \(PotholeHotspot.confirmedRideCount) separate rides become confirmed potholes.")
                .font(.plex(.caption))
                .foregroundStyle(Color.receiptMuted)
        }
        .deargormintCard()
    }

    private var hotspotMap: some View {
        VStack(alignment: .leading, spacing: 8) {
            Map(position: $position) {
                ForEach(store.hotspots) { hotspot in
                    Marker(
                        hotspot.status.title,
                        systemImage: hotspot.worstSeverity.systemImage,
                        coordinate: hotspot.coordinate
                    )
                    .tint(hotspot.status.tint)
                }
            }
            .mapStyle(.standard(elevation: .flat))
            .frame(height: 340)
            .clipShape(.rect(cornerRadius: DearGormintLayout.cardRadius))

            Text("Jolts within \(Int(HotspotClusterer.mergeRadiusMeters)) m of each other count as one spot. Stays on this iPhone.")
                .font(.plex(.footnote))
                .foregroundStyle(.secondary)
        }
    }

    private var summary: some View {
        MetricGroup {
            MetricTile(title: "Spots", value: "\(store.hotspots.count)")
            MetricTile(
                title: "Confirmed",
                value: "\(store.hotspots.count { $0.status == .confirmed })",
                detail: "\(PotholeHotspot.confirmedRideCount)+ rides"
            )
            MetricTile(
                title: "Warned",
                value: "\(store.hotspots.count { $0.isWarnable })",
                detail: "while riding"
            )
        }
    }

    private var hotspotList: some View {
        VStack(alignment: .leading, spacing: DearGormintLayout.itemSpacing) {
            Text("Worst spots")
                .font(.plex(.headline, .medium))
            let shown = Array(store.hotspots.prefix(Self.listLimit))
            ForEach(shown) { hotspot in
                HotspotRow(hotspot: hotspot) {
                    position = .camera(MapCamera(centerCoordinate: hotspot.coordinate, distance: 600))
                }
                if hotspot.id != shown.last?.id { Divider() }
            }
            if store.hotspots.count > Self.listLimit {
                Text("+ \(store.hotspots.count - Self.listLimit) more on the map")
                    .font(.plex(.caption))
                    .foregroundStyle(.secondary)
            }
        }
        .deargormintCard()
    }

    private var warningsCard: some View {
        VStack(alignment: .leading, spacing: DearGormintLayout.itemSpacing) {
            Toggle(isOn: $warningsEnabled) {
                Label("Pothole warnings", systemImage: "speaker.wave.2.fill")
                    .font(.plex(.subheadline, .medium))
            }
            .tint(Color.receiptInk)
            Text("During a ride, your phone says “Pothole ahead” before a spot you have hit on 2 or more rides, or any severe spot. Works through helmet earphones. Keep the app open while riding.")
                .font(.plex(.caption))
                .foregroundStyle(.secondary)
        }
        .deargormintCard()
    }
}

private struct HotspotRow: View {
    let hotspot: PotholeHotspot
    let onShowOnMap: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: hotspot.worstSeverity.systemImage)
                .foregroundStyle(hotspot.status.tint)
                .frame(width: 28)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(hotspot.status.title) · \(hotspot.worstSeverity.title)")
                    .font(.plex(.subheadline, .medium))
                Text("\(hotspot.hitCount) hit\(hotspot.hitCount == 1 ? "" : "s") on \(hotspot.rideCount) ride\(hotspot.rideCount == 1 ? "" : "s") · last \(hotspot.lastHitAt.formatted(.relative(presentation: .named)))")
                    .font(.plex(.caption))
                    .foregroundStyle(.secondary)
                HStack(spacing: 16) {
                    Button("Show on map", action: onShowOnMap)
                    Link("Open in Maps", destination: hotspot.appleMapsURL)
                }
                .font(.plex(.caption, .medium))
                .padding(.top, 4)
            }
            Spacer(minLength: 0)
        }
        .buttonStyle(.borderless)
    }
}

extension PotholeHotspot.Status {
    var title: String {
        switch self {
        case .confirmed: "Confirmed"
        case .repeated: "Repeat"
        case .single: "One-off"
        }
    }

    var tint: Color {
        switch self {
        case .confirmed: .red
        case .repeated: .orange
        case .single: .gray
        }
    }
}
