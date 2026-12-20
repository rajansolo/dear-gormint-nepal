import SwiftUI

struct HomeView: View {
    @ObservedObject var store: RideStore
    @ObservedObject var session: RideSessionController

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DearGormintLayout.sectionSpacing) {
                    header
                    receipt
                    startButton
                    safetyNote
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
                Text("The bump bill")
                    .font(.plex(.largeTitle, .medium))
                    .accessibilityAddTraits(.isHeader)
                Text("Kathmandu roads. My lower back says dhanyabad.")
                    .font(.plex(.subheadline))
                    .foregroundStyle(Color.receiptMuted)
            }
        }
    }

    private var receipt: some View {
        VStack(alignment: .leading, spacing: DearGormintLayout.itemSpacing) {
            ImpactCost(title: "ESTIMATED TOTAL", amount: store.totalClaimed)
            Text("\(store.rides.count) rides · \(store.totalEvents) jhatkas")
                .font(.plex(.caption))
            Divider()
            recentRides
            Text("Estimated from the bumps your phone recorded.")
                .font(.plex(.footnote))
                .foregroundStyle(.secondary)
        }
        .deargormintCard()
    }

    private var startButton: some View {
        Button {
            session.startRide()
        } label: {
            HStack {
                Label("Start Ride", systemImage: "location.fill")
                Spacer()
                Image(systemName: "arrow.up.right")
                    .accessibilityHidden(true)
            }
            .font(.plex(.headline, .medium))
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .foregroundStyle(.white)
            .background(Color.receiptInk, in: .rect(cornerRadius: DearGormintLayout.cardRadius))
        }
        .buttonStyle(.plain)
        .disabled(session.state != .idle)
        .opacity(session.state == .idle ? 1 : 0.5)
    }

    @ViewBuilder
    private var recentRides: some View {
        VStack(alignment: .leading, spacing: 0) {
            if store.rides.isEmpty {
                Text("No rides yet")
                    .font(.plex(.subheadline, .medium))
                Text("Take the road you usually warn people about.")
                    .font(.plex(.caption))
                    .foregroundStyle(Color.receiptMuted)
                    .padding(.top, 4)
            } else {
                ForEach(store.rides.prefix(3)) { ride in
                    NavigationLink {
                        RideDetailView(ride: ride, store: store)
                    } label: {
                        HStack(spacing: DearGormintLayout.itemSpacing) {
                            RideRow(ride: ride)
                            Image(systemName: "chevron.right")
                                .font(.plex(.caption))
                                .foregroundStyle(.tertiary)
                                .accessibilityHidden(true)
                        }
                        .frame(minHeight: 44)
                        .padding(.vertical, 6)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    if ride.id != store.rides.prefix(3).last?.id { Divider() }
                }
            }
        }
    }

    private var safetyNote: some View {
        Label(
            "Use a vibration-dampening mount. Mount before moving and use the phone only when stopped.",
            systemImage: "exclamationmark.shield.fill"
        )
        .font(.plex(.caption))
        .foregroundStyle(.secondary)
    }
}
