import CoreText
import SwiftUI
import UIKit

struct RecordingGuidePageControls: Equatable, Sendable {
    let showsClose: Bool
    let showsSkip: Bool
    let showsBack: Bool
    let primaryAssetName: String
    let primaryDiameter: CGFloat
    let primaryIconSize: CGFloat
}

extension RecordingGuidePage {
    var title: String {
        switch self {
        case .tripod: "Tripod Setup"
        case .height: "Height Guidelines"
        case .zoom: "Zoom Guidelines"
        case .reminders: "Reminders"
        }
    }

    var controls: RecordingGuidePageControls {
        switch self {
        case .tripod:
            RecordingGuidePageControls(
                showsClose: true,
                showsSkip: true,
                showsBack: false,
                primaryAssetName: MavioUI.Assets.recordingTripodNext,
                primaryDiameter: RecordingGuideLayout.navigationControlDiameter,
                primaryIconSize: RecordingGuideLayout.navigationIconSize
            )
        case .height, .zoom:
            RecordingGuidePageControls(
                showsClose: true,
                showsSkip: true,
                showsBack: true,
                primaryAssetName: MavioUI.Assets.recordingGuideNext,
                primaryDiameter: RecordingGuideLayout.navigationControlDiameter,
                primaryIconSize: RecordingGuideLayout.navigationIconSize
            )
        case .reminders:
            RecordingGuidePageControls(
                showsClose: true,
                showsSkip: false,
                showsBack: true,
                primaryAssetName: MavioUI.Assets.recordingGuideCamera,
                primaryDiameter: RecordingGuideLayout.finalActionDiameter,
                primaryIconSize: RecordingGuideLayout.finalActionIconSize
            )
        }
    }
}

enum RecordingGuideCopy {
    static let tripodCaption = "Place your tripod in the green area"
    static let heightDescription = "Ensure that a few feet behind each baseline is visible and that the top of the net doesn't overlap with the far service/base line."
    static let zoomDescription = "For optimal accuracy, zoom in as close to the court as you can while still keeping all corners of the singles court visible on screen."
    static let reminders = [
        "Try to position your device in the shade whenever possible.",
        "Enable Fitness Focus to ensure calls don\u{2019}t interrupt your recording.",
        "Turn on Low Power Mode to help your battery last longer."
    ]
}

enum RecordingGuidelineSpec {
    static let labels = ["GOOD", "BETTER", "OPTIMAL", "SUBOPTIMAL"]
    static let labelColorHexes: [UInt32] = [
        RecordingDesign.Color.goodHex,
        RecordingDesign.Color.betterHex,
        RecordingDesign.Color.optimalHex,
        RecordingDesign.Color.suboptimalHex
    ]
    static let heightAssetNames = [
        MavioUI.Assets.recordingHeightGood,
        MavioUI.Assets.recordingHeightBetter,
        MavioUI.Assets.recordingHeightOptimal,
        MavioUI.Assets.recordingHeightSuboptimal
    ]
    static let zoomAssetNames = [
        MavioUI.Assets.recordingZoomGood,
        MavioUI.Assets.recordingZoomBetter,
        MavioUI.Assets.recordingZoomOptimal,
        MavioUI.Assets.recordingZoomSuboptimal
    ]
    static let reminderAssetNames = [
        MavioUI.Assets.recordingReminderShade,
        MavioUI.Assets.recordingReminderFitnessFocus,
        MavioUI.Assets.recordingReminderLowPower
    ]
}

struct RecordingGuidePageContent: View {
    let page: RecordingGuidePage
    let viewport: RecordingGuideViewport

    @ViewBuilder
    var body: some View {
        switch page {
        case .tripod:
            RecordingTripodGuidePage(viewport: viewport)
        case .height:
            RecordingGuidelineGuidePage(kind: .height, viewport: viewport)
        case .zoom:
            RecordingGuidelineGuidePage(kind: .zoom, viewport: viewport)
        case .reminders:
            RecordingRemindersGuidePage(viewport: viewport)
        }
    }
}

struct RecordingTripodGuidePage: View {
    let viewport: RecordingGuideViewport

    var body: some View {
        let imageFrame = RecordingGuideLayout.tripodImageFrame(in: viewport)
        let captionFrame = RecordingGuideLayout.tripodCaptionFrame(in: viewport)
        ZStack(alignment: .topLeading) {
            Image(MavioUI.Assets.recordingTripod)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .recordingGuideFrame(imageFrame)

            Text(RecordingGuideCopy.tripodCaption)
                .font(RecordingGuideTypography.font(
                    size: RecordingGuideLayout.tripodCaptionFontSize,
                    weight: RecordingGuideLayout.tripodCaptionFontWeight
                ))
                .foregroundStyle(.white.opacity(RecordingGuideLayout.tripodCaptionOpacity))
                .lineLimit(1)
                .multilineTextAlignment(.center)
                .recordingGuideFrame(captionFrame)
        }
        .frame(width: viewport.size.width, height: viewport.size.height)
    }
}

struct RecordingGuidelineGuidePage: View {
    let kind: RecordingGuidelineKind
    let viewport: RecordingGuideViewport

    private var assetNames: [String] {
        kind == .height ? RecordingGuidelineSpec.heightAssetNames : RecordingGuidelineSpec.zoomAssetNames
    }

    private var description: String {
        kind == .height ? RecordingGuideCopy.heightDescription : RecordingGuideCopy.zoomDescription
    }

    var body: some View {
        let imageFrames = RecordingGuideLayout.guidelineImageFrames(in: viewport)
        let labelFrames = RecordingGuideLayout.guidelineLabelFrames(in: viewport)
        let descriptionFrame = RecordingGuideLayout.guidelineDescriptionFrame(for: kind, in: viewport)

        ZStack(alignment: .topLeading) {
            ForEach(0..<4, id: \.self) { index in
                Image(assetNames[index])
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .recordingGuideFrame(imageFrames[index])

                Text(RecordingGuidelineSpec.labels[index])
                    .font(RecordingGuideTypography.font(
                        size: RecordingGuideLayout.guidelineLabelFontSize,
                        weight: RecordingGuideLayout.guidelineLabelFontWeight
                    ))
                    .foregroundStyle(Color.recordingGuide(hex: RecordingGuidelineSpec.labelColorHexes[index]))
                    .lineLimit(1)
                    .multilineTextAlignment(.center)
                    .recordingGuideFrame(labelFrames[index])
            }

            RecordingGuideFixedLineText(
                text: description,
                width: descriptionFrame.width,
                alignment: .center
            )
                .recordingGuideFrame(descriptionFrame)
        }
        .frame(width: viewport.size.width, height: viewport.size.height)
    }
}

struct RecordingRemindersGuidePage: View {
    let viewport: RecordingGuideViewport

    var body: some View {
        let cardFrame = RecordingGuideLayout.reminderCardFrame(in: viewport)
        let iconFrames = RecordingGuideLayout.reminderIconFrames(in: viewport)
        let textFrames = RecordingGuideLayout.reminderTextFrames(in: viewport)

        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: RecordingGuideLayout.reminderCardCornerRadius)
                .fill(Color.recordingGuide(hex: RecordingGuideLayout.reminderCardHex))
                .recordingGuideFrame(cardFrame)

            ForEach(0..<3, id: \.self) { index in
                Image(RecordingGuidelineSpec.reminderAssetNames[index])
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .recordingGuideFrame(iconFrames[index])

                RecordingGuideFixedLineText(
                    text: RecordingGuideCopy.reminders[index],
                    width: textFrames[index].width,
                    alignment: .left
                )
                    .recordingGuideFrame(textFrames[index], alignment: .leading)
            }
        }
        .frame(width: viewport.size.width, height: viewport.size.height)
    }
}

struct RecordingGuideFixedLineText: UIViewRepresentable {
    let text: String
    let width: CGFloat
    let alignment: NSTextAlignment

    func makeUIView(context: Context) -> RecordingGuideFixedLineLabel {
        Self.makeLabel(text: text, width: width, alignment: alignment)
    }

    func updateUIView(_ label: RecordingGuideFixedLineLabel, context: Context) {
        label.configure(
            text: text,
            width: width,
            alignment: alignment
        )
    }

    static func makeLabel(
        text: String,
        width: CGFloat,
        alignment: NSTextAlignment
    ) -> RecordingGuideFixedLineLabel {
        let label = RecordingGuideFixedLineLabel()
        label.configure(text: text, width: width, alignment: alignment)
        return label
    }

    fileprivate static func attributedLines(
        text: String,
        width: CGFloat,
        alignment: NSTextAlignment
    ) -> [NSAttributedString] {
        let paragraph = NSMutableParagraphStyle()
        paragraph.minimumLineHeight = RecordingGuideLayout.guidelineDescriptionLineHeight
        paragraph.maximumLineHeight = RecordingGuideLayout.guidelineDescriptionLineHeight
        paragraph.alignment = alignment
        paragraph.lineBreakMode = .byClipping

        let fontName = MavioUI.Typography.interFontName(for: .regular)
        let font = UIFont(name: fontName, size: RecordingGuideLayout.guidelineDescriptionFontSize)
            ?? UIFont.systemFont(ofSize: RecordingGuideLayout.guidelineDescriptionFontSize)
        let attributes: [NSAttributedString.Key: Any] = [
                .font: font,
                .foregroundColor: UIColor.white.withAlphaComponent(
                    RecordingGuideLayout.guidelineDescriptionOpacity
                ),
                .paragraphStyle: paragraph
        ]

        return balancedTwoLines(text, width: width, attributes: attributes).map {
            NSAttributedString(string: $0, attributes: attributes)
        }
    }

    private static func balancedTwoLines(
        _ text: String,
        width: CGFloat,
        attributes: [NSAttributedString.Key: Any]
    ) -> [String] {
        let words = text.split(separator: " ").map(String.init)
        guard words.count > 1 else { return [text] }

        let candidates = (1..<words.count).compactMap { split -> (lines: [String], score: CGFloat)? in
            let first = words[..<split].joined(separator: " ")
            let second = words[split...].joined(separator: " ")
            let firstWidth = inkWidth(first, attributes: attributes)
            let secondWidth = inkWidth(second, attributes: attributes)

            guard firstWidth <= width, secondWidth <= width else { return nil }
            return ([first, second], abs(firstWidth - secondWidth))
        }

        return candidates.min { $0.score < $1.score }?.lines ?? [text]
    }

    static func inkBounds(for line: NSAttributedString) -> CGRect {
        CTLineGetBoundsWithOptions(
            CTLineCreateWithAttributedString(line),
            [.useGlyphPathBounds]
        )
    }

    private static func inkWidth(
        _ text: String,
        attributes: [NSAttributedString.Key: Any]
    ) -> CGFloat {
        inkBounds(for: NSAttributedString(string: text, attributes: attributes)).width
    }
}

final class RecordingGuideFixedLineLabel: UIView {
    private(set) var renderedLines: [NSAttributedString] = []
    private(set) var textAlignment: NSTextAlignment = .left
    let numberOfLines = RecordingGuideLayout.guidelineDescriptionMaximumLines
    let lineBreakMode: NSLineBreakMode = .byClipping
    let adjustsFontForContentSizeCategory = false

    func configure(text: String, width: CGFloat, alignment: NSTextAlignment) {
        renderedLines = RecordingGuideFixedLineText.attributedLines(
            text: text,
            width: width,
            alignment: alignment
        )
        textAlignment = alignment
        isAccessibilityElement = true
        accessibilityLabel = text
        backgroundColor = .clear
        setNeedsDisplay()
    }

    override func draw(_ rect: CGRect) {
        guard let context = UIGraphicsGetCurrentContext() else { return }

        context.saveGState()
        context.textMatrix = .identity
        context.translateBy(x: 0, y: bounds.height)
        context.scaleBy(x: 1, y: -1)

        for (index, attributedLine) in renderedLines.prefix(numberOfLines).enumerated() {
            let line = CTLineCreateWithAttributedString(attributedLine)
            let inkBounds = RecordingGuideFixedLineText.inkBounds(for: attributedLine)
            let x = switch textAlignment {
            case .center:
                (bounds.width - inkBounds.width) / 2 - inkBounds.minX
            case .right:
                bounds.width - inkBounds.maxX
            default:
                -inkBounds.minX
            }

            var ascent: CGFloat = 0
            var descent: CGFloat = 0
            CTLineGetTypographicBounds(line, &ascent, &descent, nil)
            let lineHeight = RecordingGuideLayout.guidelineDescriptionLineHeight
            let baselineFromTop = CGFloat(index) * lineHeight
                + (lineHeight - ascent - descent) / 2
                + ascent
            context.textPosition = CGPoint(x: x, y: bounds.height - baselineFromTop)
            CTLineDraw(line, context)
        }

        context.restoreGState()
    }
}

enum RecordingGuideTypography {
    static func font(size: CGFloat, weight: RecordingGuideFontWeight) -> Font {
        Font.custom(
            MavioUI.Typography.interFontName(for: swiftUIWeight(weight)),
            fixedSize: size
        )
    }

    private static func swiftUIWeight(_ weight: RecordingGuideFontWeight) -> Font.Weight {
        switch weight {
        case .regular: .regular
        case .medium: .medium
        case .semibold: .semibold
        }
    }
}

extension View {
    func recordingGuideFrame(
        _ frame: CGRect,
        alignment: Alignment = .center
    ) -> some View {
        self
            .frame(width: frame.width, height: frame.height, alignment: alignment)
            .position(x: frame.midX, y: frame.midY)
    }
}
