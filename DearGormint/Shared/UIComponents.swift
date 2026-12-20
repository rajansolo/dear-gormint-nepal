import SwiftUI

extension Font {
    enum PlexWeight: String {
        case regular = "IBMPlexSans"
        case medium = "IBMPlexSans-Medm"
        case bold = "IBMPlexSans-Bold"
    }

    static func plex(_ style: TextStyle, _ weight: PlexWeight = .regular) -> Font {
        let size: CGFloat
        switch style {
        case .largeTitle: size = 34
        case .title: size = 28
        case .title2: size = 22
        case .title3: size = 20
        case .headline, .body: size = 17
        case .callout: size = 16
        case .subheadline: size = 15
        case .footnote: size = 13
        case .caption: size = 12
        case .caption2: size = 11
        @unknown default: size = 17
        }
        return .custom(weight.rawValue, size: size, relativeTo: style)
    }
}

enum DearGormintLayout {
    static let screenInset: CGFloat = 16
    static let sectionSpacing: CGFloat = 24
    static let itemSpacing: CGFloat = 12
    static let cardRadius: CGFloat = 6
}

extension View {
    func deargormintCard() -> some View {
        self.padding(DearGormintLayout.screenInset)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.receiptPaper, in: .rect(cornerRadius: DearGormintLayout.cardRadius))
            .overlay {
                RoundedRectangle(cornerRadius: DearGormintLayout.cardRadius)
                    .strokeBorder(Color.receiptInk.opacity(0.14))
                    .allowsHitTesting(false)
            }
    }
}

extension Color {
    static let receiptCanvas = Color(red: 242 / 255, green: 243 / 255, blue: 245 / 255)
    static let receiptPaper = Color(red: 1, green: 254 / 255, blue: 250 / 255)
    static let receiptInk = Color(red: 32 / 255, green: 33 / 255, blue: 36 / 255)
    static let receiptMuted = Color(red: 86 / 255, green: 91 / 255, blue: 102 / 255)
}

enum DearGormintFormat {
    static func rupees(_ amount: Int) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        // Nepali Rupee (NPR). en_IN gives the same lakh/crore digit grouping used in Nepal.
        formatter.currencyCode = "NPR"
        formatter.locale = Locale(identifier: "en_IN")
        formatter.currencySymbol = "Rs. "
        formatter.maximumFractionDigits = 0
        return formatter.string(from: NSNumber(value: amount)) ?? "Rs. \(amount)"
    }

    static func distance(_ meters: Double) -> String {
        if meters >= 1_000 {
            return String(format: "%.1f km", meters / 1_000)
        }
        return "\(Int(meters.rounded())) m"
    }

    static func duration(_ duration: TimeInterval) -> String {
        let totalSeconds = max(0, Int(duration.rounded()))
        let hours = totalSeconds / 3_600
        let minutes = (totalSeconds % 3_600) / 60
        let seconds = totalSeconds % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, seconds)
        }
        return String(format: "%02d:%02d", minutes, seconds)
    }

    static func speed(_ metersPerSecond: Double?) -> String {
        guard let metersPerSecond else { return "—" }
        return String(format: "%.0f km/h", metersPerSecond * 3.6)
    }
}

struct ImpactCost: View {
    let title: String
    let amount: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.plex(.caption, .bold))
                .foregroundStyle(Color.receiptMuted)
            Text(DearGormintFormat.rupees(amount))
                .font(.plex(.largeTitle, .bold))
                .foregroundStyle(Color.receiptInk)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.65)
        }
        .accessibilityElement(children: .combine)
    }
}

struct RideRow: View {
    let ride: RideSummary
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(spacing: DearGormintLayout.itemSpacing))
        layout {
            VStack(alignment: .leading, spacing: 4) {
                Text(ride.startedAt, format: .dateTime.day().month().year().hour().minute())
                    .font(.plex(.subheadline, .medium))
                Text("\(DearGormintFormat.distance(ride.distanceMeters)) · \(DearGormintFormat.duration(ride.duration)) · \(ride.events.count) impacts")
                    .font(.plex(.caption))
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(DearGormintFormat.rupees(ride.protestTotal))
                .font(.plex(.subheadline, .medium))
                .monospacedDigit()
                .fixedSize(horizontal: !dynamicTypeSize.isAccessibilitySize, vertical: false)
        }
        .accessibilityElement(children: .combine)
    }
}

struct MetricGroup<Content: View>: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ViewBuilder var content: Content

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: DearGormintLayout.itemSpacing))
            : AnyLayout(HStackLayout(alignment: .top, spacing: DearGormintLayout.itemSpacing))
        layout { content }
    }
}

struct MetricTile: View {
    let title: String
    let value: String
    var detail: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.plex(.caption))
                .foregroundStyle(.secondary)
            Text(value)
                .font(.plex(.title3, .bold))
                .monospacedDigit()
            if let detail {
                Text(detail)
                    .font(.plex(.caption2))
                    .foregroundStyle(.secondary)
            }
        }
        .deargormintCard()
    }
}

struct ImpactRow: View {
    let event: ImpactEvent

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: event.severity.systemImage)
                .foregroundStyle(event.severity.tint)
                .frame(width: 28)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(event.severity.title) impact")
                    .font(.plex(.subheadline, .medium))
                Text("Score \(event.impactScore) · \(DearGormintFormat.duration(event.elapsedTime))")
                    .font(.plex(.caption))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Text(DearGormintFormat.rupees(ProtestRateCard.current.amount(for: event.severity)))
                .font(.plex(.subheadline, .bold))
        }
    }

}

extension ImpactSeverity {
    var tint: Color {
        switch self {
        case .minor: .orange
        case .major: .red
        case .catastrophic: .purple
        }
    }
}
