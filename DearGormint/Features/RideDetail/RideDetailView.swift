import MapKit
import SwiftUI

struct RideDetailView: View {
    let ride: RideSummary
    @ObservedObject var store: RideStore

    @Environment(\.dismiss) private var dismiss
    @State private var isConfirmingDeletion = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DearGormintLayout.sectionSpacing) {
                reportCard
                stats
                rideMap
                breakdown
                eventList
                exportSection
                methodology
            }
            .padding(DearGormintLayout.screenInset)
        }
        .background(Color.receiptCanvas.ignoresSafeArea())
        .foregroundStyle(Color.receiptInk)
        .navigationTitle("Ride Details")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Delete", role: .destructive) {
                    isConfirmingDeletion = true
                }
            }
        }
        .confirmationDialog(
            "Delete this ride and its raw CSV files?",
            isPresented: $isConfirmingDeletion,
            titleVisibility: .visible
        ) {
            Button("Delete Ride", role: .destructive) {
                store.delete(ride)
                dismiss()
            }
            Button("Cancel", role: .cancel) {}
        }
    }

    private var reportCard: some View {
        VStack(alignment: .leading, spacing: DearGormintLayout.itemSpacing) {
            Text("The bike’s fine. Thanks for asking.")
                .font(.plex(.title2, .bold))
            ImpactCost(title: "The bump bill", amount: ride.protestTotal)
            Text("Estimated from the bumps your phone recorded.")
                .font(.plex(.footnote))
                .foregroundStyle(.secondary)
            Text("Report ID KTM/\(ride.startedAt.formatted(.dateTime.year()))/\(ride.id.uuidString.prefix(6).uppercased())")
                .font(.plex(.caption))
                .foregroundStyle(.secondary)
        }
        .deargormintCard()
    }

    @ViewBuilder
    private var rideMap: some View {
        if !ride.route.isEmpty || ride.events.contains(where: { $0.coordinate != nil }) {
            VStack(alignment: .leading, spacing: 8) {
                routeMap
                Text("Exact route stays on this iPhone until you export it.")
                    .font(.plex(.footnote))
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var routeMap: some View {
        Map(initialPosition: .region(mapRegion)) {
            if ride.route.count >= 2 {
                MapPolyline(coordinates: ride.route.map(\.coordinate))
                    .stroke(Color.receiptInk, lineWidth: 4)
            }
            ForEach(ride.events) { event in
                if let coordinate = event.coordinate {
                    Marker(event.severity.title, systemImage: event.severity.systemImage, coordinate: coordinate)
                        .tint(event.severity.tint)
                }
            }
        }
        .mapStyle(.standard(elevation: .flat))
        .frame(height: 280)
        .clipShape(.rect(cornerRadius: DearGormintLayout.cardRadius))
    }

    private var stats: some View {
        MetricGroup {
            MetricTile(title: "Distance", value: DearGormintFormat.distance(ride.distanceMeters))
            MetricTile(title: "Duration", value: DearGormintFormat.duration(ride.duration))
            MetricTile(title: "Jhatkas", value: "\(ride.events.count)")
        }
    }

    private var breakdown: some View {
        VStack(alignment: .leading, spacing: DearGormintLayout.itemSpacing) {
            Text("Where that number came from")
                .font(.plex(.headline, .medium))
            invoiceLine(
                "Minor impacts × \(ride.minorCount)",
                amount: ride.minorCount * ProtestRateCard.current.minorAmount
            )
            invoiceLine(
                "Major impacts × \(ride.majorCount)",
                amount: ride.majorCount * ProtestRateCard.current.majorAmount
            )
            invoiceLine(
                "Severe impacts × \(ride.catastrophicCount)",
                amount: ride.catastrophicCount * ProtestRateCard.current.catastrophicAmount
            )
            if ride.majorCount + ride.catastrophicCount > 0 {
                invoiceLine(
                    "Bad stretch surcharge",
                    amount: ProtestRateCard.current.riderDiscomfortSurcharge
                )
            }
            Divider()
            invoiceLine("Estimated total", amount: ride.protestTotal, isBold: true)
        }
        .deargormintCard()
    }

    @ViewBuilder
    private var eventList: some View {
        VStack(alignment: .leading, spacing: DearGormintLayout.itemSpacing) {
            Text("Recorded jhatkas")
                .font(.plex(.headline, .medium))
            if ride.events.isEmpty {
                Text("No jhatkas recorded. Same route tomorrow?")
                    .font(.plex(.subheadline))
                    .foregroundStyle(.secondary)
            } else {
                ForEach(ride.events) { event in
                    ImpactRow(event: event)
                    if event.id != ride.events.last?.id {
                        Divider()
                    }
                }
            }
        }
        .deargormintCard()
    }

    private var exportSection: some View {
        VStack(alignment: .leading, spacing: DearGormintLayout.itemSpacing) {
            Text("Share & Export")
                .font(.plex(.headline, .medium))
            ShareLink(item: protestShareText) {
                Label("Share Ride Summary", systemImage: "square.and.arrow.up")
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.borderedProminent)
            .tint(Color.receiptInk)

            if let motionURL = store.fileURL(forRelativePath: ride.motionCSVRelativePath) {
                ShareLink(item: motionURL) {
                    Label("Share Motion CSV", systemImage: "waveform.path")
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.bordered)
            }
            if let locationURL = store.fileURL(forRelativePath: ride.locationCSVRelativePath) {
                ShareLink(item: locationURL) {
                    Label("Share Location CSV", systemImage: "location")
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.bordered)
            }
        }
        .controlSize(.large)
        .deargormintCard()
    }

    private var methodology: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("How impacts are measured", systemImage: "waveform.path.ecg")
                .font(.plex(.subheadline, .medium))
            Text("Phone sensors detect road impacts. Confirming a pothole requires a visual check. Detector \(ride.detectorVersion) recorded \(ride.motionSampleCount) motion samples and \(ride.locationSampleCount) GPS samples.")
                .font(.plex(.caption))
                .foregroundStyle(.secondary)
        }
    }

    private var protestShareText: String {
        """
        Dear Gormint · Ride Summary
        Report ID KTM/\(ride.startedAt.formatted(.dateTime.year()))/\(ride.id.uuidString.prefix(6).uppercased())

        \(DearGormintFormat.distance(ride.distanceMeters)) ridden · \(ride.events.count) sensor-detected road impacts
        Estimated impact cost: \(DearGormintFormat.rupees(ride.protestTotal))

        The estimate uses Dear Gormint’s impact rates. Phone sensors detect road impacts. Confirming a pothole requires a visual check.
        """
    }

    private func invoiceLine(_ title: String, amount: Int, isBold: Bool = false) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(DearGormintFormat.rupees(amount))
                .monospacedDigit()
        }
        .font(isBold ? .plex(.headline, .bold) : .plex(.subheadline))
    }

    private var mapRegion: MKCoordinateRegion {
        let coordinates = ride.route.map(\.coordinate) + ride.events.compactMap(\.coordinate)
        guard let first = coordinates.first else {
            return MKCoordinateRegion(
                center: CLLocationCoordinate2D(latitude: 12.9716, longitude: 77.5946),
                span: MKCoordinateSpan(latitudeDelta: 0.1, longitudeDelta: 0.1)
            )
        }

        let latitudes = coordinates.map(\.latitude)
        let longitudes = coordinates.map(\.longitude)
        let minimumLatitude = latitudes.min() ?? first.latitude
        let maximumLatitude = latitudes.max() ?? first.latitude
        let minimumLongitude = longitudes.min() ?? first.longitude
        let maximumLongitude = longitudes.max() ?? first.longitude

        return MKCoordinateRegion(
            center: CLLocationCoordinate2D(
                latitude: (minimumLatitude + maximumLatitude) / 2,
                longitude: (minimumLongitude + maximumLongitude) / 2
            ),
            span: MKCoordinateSpan(
                latitudeDelta: max(0.01, (maximumLatitude - minimumLatitude) * 1.35),
                longitudeDelta: max(0.01, (maximumLongitude - minimumLongitude) * 1.35)
            )
        )
    }

}
