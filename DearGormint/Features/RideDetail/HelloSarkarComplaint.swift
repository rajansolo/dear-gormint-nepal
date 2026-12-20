import SwiftUI
import UIKit

extension RideSummary {
    var reportID: String {
        "KTM/\(startedAt.formatted(.dateTime.year()))/\(id.uuidString.prefix(6).uppercased())"
    }
}

/// A complaint letter for Hello Sarkar (Office of the Prime Minister's grievance service),
/// listing the pothole spots from one ride, in Nepali and English.
struct HelloSarkarComplaint {
    static let portalURL = URL(string: "https://gunaso.opmcm.gov.np")!
    static let hotlineURL = URL(string: "tel:1111")!
    static let messagingNumber = "+977 9851145045"
    static let maximumLocations = 15

    let ride: RideSummary
    let locations: [PotholeHotspot]

    init(ride: RideSummary, hotspots: [PotholeHotspot]) {
        self.ride = ride
        let onThisRide = hotspots.filter { $0.rideIDs.contains(ride.id) }
        let serious = onThisRide.filter { $0.worstSeverity != .minor || $0.rideCount >= 2 }
        let chosen = serious.isEmpty ? onThisRide : serious
        locations = Array(
            chosen.sorted { lhs, rhs in
                if lhs.worstSeverity.rank != rhs.worstSeverity.rank {
                    return lhs.worstSeverity.rank > rhs.worstSeverity.rank
                }
                if lhs.rideCount != rhs.rideCount { return lhs.rideCount > rhs.rideCount }
                return lhs.hitCount > rhs.hitCount
            }
            .prefix(Self.maximumLocations)
        )
    }

    var pdfFileName: String {
        "HelloSarkar-\(ride.reportID.replacingOccurrences(of: "/", with: "-")).pdf"
    }

    var text: String {
        nepaliLetter + "\n\n────────────\n\n" + englishLetter
    }

    private var rideDate: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: ride.startedAt)
    }

    private var nepaliLetter: String {
        let lines = locations.enumerated().map { index, spot in
            "\(index + 1). \(Self.nepaliSeverity(spot.worstSeverity)) झट्का — \(spot.rideCount) फरक यात्रामा \(spot.hitCount) पटक\n   \(spot.googleMapsURL.absoluteString)"
        }
        return """
        विषय: सडकका खाल्डाहरू मर्मत गरिदिने सम्बन्धमा।

        श्रीमान्,
        मिति \(rideDate) मा मैले मोटरसाइकलमा \(DearGormintFormat.distance(ride.distanceMeters)) यात्रा गर्दा तल उल्लेखित स्थानहरूमा सडकका खाल्डाका कारण कडा झट्का लागेको छ। यी स्थानहरूको निरीक्षण गरी चाँडो मर्मत गरिदिनुहुन विनम्र अनुरोध गर्दछु।

        स्थानहरू:
        \(lines.joined(separator: "\n"))

        यी स्थानहरू मोबाइल फोनको सेन्सरले पत्ता लगाएका हुन्, त्यसैले स्थलगत निरीक्षण आवश्यक छ।

        रिपोर्ट नं.: \(ride.reportID)
        धन्यवाद।
        """
    }

    private var englishLetter: String {
        let lines = locations.enumerated().map { index, spot in
            "\(index + 1). \(spot.worstSeverity.title) impact — hit \(spot.hitCount) time\(spot.hitCount == 1 ? "" : "s") on \(spot.rideCount) separate ride\(spot.rideCount == 1 ? "" : "s")\n   \(spot.googleMapsURL.absoluteString)"
        }
        return """
        Subject: Request to repair potholes

        Dear Sir/Madam,
        On \(rideDate), while riding my motorcycle for \(DearGormintFormat.distance(ride.distanceMeters)), I hit severe road impacts at the locations listed below. I kindly request an inspection and prompt repair.

        Locations:
        \(lines.joined(separator: "\n"))

        These locations were detected by a phone's motion sensors; please verify on site.

        Estimated cost to the rider (Dear Gormint rate card): \(DearGormintFormat.rupees(ride.protestTotal))
        Report ID: \(ride.reportID)
        Thank you.
        """
    }

    private static func nepaliSeverity(_ severity: ImpactSeverity) -> String {
        switch severity {
        case .minor: "सामान्य"
        case .major: "ठूलो"
        case .catastrophic: "गम्भीर"
        }
    }

    /// Renders the letter as an A4 PDF in the temporary folder.
    @MainActor
    func writePDF() throws -> URL {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = 3
        let body = NSMutableAttributedString(
            string: "Dear Gormint · Hello Sarkar complaint\n\n",
            attributes: [.font: UIFont.boldSystemFont(ofSize: 15), .paragraphStyle: paragraph]
        )
        body.append(NSAttributedString(
            string: text,
            attributes: [.font: UIFont.systemFont(ofSize: 11.5), .paragraphStyle: paragraph]
        ))

        let renderer = A4PageRenderer()
        renderer.addPrintFormatter(UISimpleTextPrintFormatter(attributedText: body), startingAtPageAt: 0)

        let data = NSMutableData()
        UIGraphicsBeginPDFContextToData(data, A4PageRenderer.page, nil)
        renderer.prepare(forDrawingPages: NSRange(location: 0, length: renderer.numberOfPages))
        for page in 0..<renderer.numberOfPages {
            UIGraphicsBeginPDFPage()
            renderer.drawPage(at: page, in: UIGraphicsGetPDFContextBounds())
        }
        UIGraphicsEndPDFContext()

        let url = FileManager.default.temporaryDirectory.appendingPathComponent(pdfFileName)
        try data.write(to: url, options: .atomic)
        return url
    }
}

private final class A4PageRenderer: UIPrintPageRenderer {
    static let page = CGRect(x: 0, y: 0, width: 595.2, height: 841.8)
    override var paperRect: CGRect { Self.page }
    override var printableRect: CGRect { Self.page.insetBy(dx: 48, dy: 48) }
}

struct HelloSarkarSection: View {
    let complaint: HelloSarkarComplaint
    @State private var pdfURL: URL?
    @State private var didCopy = false

    var body: some View {
        VStack(alignment: .leading, spacing: DearGormintLayout.itemSpacing) {
            Text("Complain to Hello Sarkar")
                .font(.plex(.headline, .medium))

            if complaint.locations.isEmpty {
                Text("No GPS-tagged jhatkas on this ride, so there is nothing to report yet.")
                    .font(.plex(.subheadline))
                    .foregroundStyle(.secondary)
            } else {
                Text("A ready-made letter in Nepali and English with \(complaint.locations.count) pothole spot\(complaint.locations.count == 1 ? "" : "s") and map links. Send it on the Hello Sarkar portal, by WhatsApp or Viber to \(HelloSarkarComplaint.messagingNumber), or call 1111.")
                    .font(.plex(.subheadline))
                    .foregroundStyle(.secondary)

                ShareLink(item: complaint.text) {
                    Label("Share Complaint", systemImage: "text.bubble")
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.borderedProminent)
                .tint(Color.receiptInk)

                if let pdfURL {
                    ShareLink(item: pdfURL) {
                        Label("Share as PDF", systemImage: "doc.richtext")
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .buttonStyle(.bordered)
                }

                Button {
                    UIPasteboard.general.string = complaint.text
                    didCopy = true
                } label: {
                    Label(didCopy ? "Copied" : "Copy Text", systemImage: didCopy ? "checkmark" : "doc.on.doc")
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.bordered)

                Link(destination: HelloSarkarComplaint.portalURL) {
                    Label("Open Hello Sarkar Portal", systemImage: "safari")
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.bordered)

                Link(destination: HelloSarkarComplaint.hotlineURL) {
                    Label("Call 1111", systemImage: "phone")
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.bordered)
            }
        }
        .controlSize(.large)
        .deargormintCard()
        .task(id: complaint.text) {
            guard !complaint.locations.isEmpty else { return }
            pdfURL = try? complaint.writePDF()
        }
    }
}
