import SwiftUI

struct AnalysisSessionCard: View {
    let session: AnalysisSession
    let thumbnailURL: URL?

    var body: some View {
        HStack(spacing: 6) {
            thumbnail
                .frame(width: 68, height: 50)
                .clipShape(RoundedRectangle(cornerRadius: 6))

            VStack(alignment: .leading, spacing: 6) {
                Text(session.title)
                    .font(MavioUI.Typography.inter(15, weight: .medium))
                    .foregroundStyle(MavioUI.Colors.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)

                Text("\(Self.duration(session.originalDuration.cmTime.seconds))  |  \(statusCopy)")
                    .font(MavioUI.Typography.inter(12))
                    .foregroundStyle(MavioUI.Colors.textSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            Image(MavioUI.Assets.iconAnalysisStepComplete)
                .resizable()
                .scaledToFit()
                .saturation(0)
                .opacity(0.75)
                .frame(width: 18, height: 18)
                .padding(.trailing, 16)
        }
        .padding(.leading, 6)
        .frame(height: 62)
        .background {
            RoundedRectangle(cornerRadius: 12)
                .fill(Color(red: 0.07, green: 0.07, blue: 0.09).opacity(0.9))
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
        }
        .overlay {
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.white.opacity(0.05), lineWidth: 1)
        }
    }

    @ViewBuilder
    private var thumbnail: some View {
        if let thumbnailURL {
            AsyncImage(url: thumbnailURL) { image in
                image.resizable().scaledToFill()
            } placeholder: {
                MavioUI.Colors.cardBackground
            }
        } else {
            MavioUI.Colors.cardBackground
        }
    }

    private var statusCopy: String {
        switch session.state {
        case .preparing: "preparing"
        case .analyzing: "analyzing"
        case .completed: "complete"
        case .failed: "paused"
        }
    }

    private static func duration(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds >= 0 else { return "0:00" }
        let total = Int(seconds.rounded(.down))
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}
