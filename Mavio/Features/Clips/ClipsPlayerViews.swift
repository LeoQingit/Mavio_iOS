import CoreMedia
import SwiftUI
import UIKit

enum ClipsPalette {
    static let background = Color(red: 12 / 255, green: 12 / 255, blue: 16 / 255)
    static let surface = Color(red: 18 / 255, green: 18 / 255, blue: 24 / 255)
    static let segmented = Color(red: 32 / 255, green: 32 / 255, blue: 38 / 255)
    static let secondary = Color(red: 114 / 255, green: 114 / 255, blue: 133 / 255)
    static let lime = Color(red: 203 / 255, green: 255 / 255, blue: 61 / 255)
    static let active = Color(red: 216 / 255, green: 255 / 255, blue: 61 / 255).opacity(0.8)
    static let dead = Color(red: 35 / 255, green: 35 / 255, blue: 35 / 255)
    static let track = Color(red: 29 / 255, green: 29 / 255, blue: 29 / 255).opacity(0.4)
    static let menu = Color(red: 28 / 255, green: 28 / 255, blue: 30 / 255)
    static let selectionContent = Color(red: 8 / 255, green: 8 / 255, blue: 10 / 255)
}

enum ClipsMetrics {
    static let horizontalPadding: CGFloat = 24
    static let navigationHeight: CGFloat = 54
    static let backButtonSize: CGFloat = 44
    static let backIconSize: CGFloat = 20
    static let playerRatio: CGFloat = 177 / 327
    static let playerFooterHeight: CGFloat = 56
    static let playerRadius: CGFloat = 12
    static let rowHeight: CGFloat = 72
    static let rowRadius: CGFloat = 8
    static let speedMenuSize = CGSize(width: 72, height: 89)

    static func playerWidth(containerWidth: CGFloat) -> CGFloat {
        max(containerWidth - horizontalPadding * 2, 0)
    }

    static func videoHeight(width: CGFloat) -> CGFloat {
        (width * playerRatio).rounded()
    }

    static func ordinalWidth(maximum: Int) -> CGFloat {
        let font = UIFont(name: MavioUI.Typography.FontName.interRegular, size: 14)
            ?? .systemFont(ofSize: 14)
        // Zero-padded ordinals aren't monotonic in width with a proportional font
        // (e.g. "08" is wider than "11"), so measure every label and use the widest.
        return (1...max(maximum, 1)).reduce(CGFloat.zero) { widest, value in
            let text = ClipsFormatting.ordinal(value) as NSString
            return max(widest, ceil(text.size(withAttributes: [.font: font]).width))
        }
    }

    static func maximumTimestampWidth(duration: CMTime) -> CGFloat {
        let font = UIFont(name: MavioUI.Typography.FontName.interRegular, size: 11)
            ?? .systemFont(ofSize: 11)
        let seconds = max(Int(floor(duration.seconds)), 0)
        var maximum: CGFloat = 0
        for value in 0...seconds {
            let text = ClipsFormatting.timestamp(seconds: Double(value)) as NSString
            maximum = max(maximum, text.size(withAttributes: [.font: font]).width)
        }
        return ceil(maximum)
    }

    static func speedMenuFrame(buttonFrame: CGRect) -> CGRect {
        CGRect(
            x: buttonFrame.maxX - speedMenuSize.width,
            y: buttonFrame.maxY - 2,
            width: speedMenuSize.width,
            height: speedMenuSize.height
        )
    }
}

enum ClipScrubTranslation {
    static func fraction(start: Double, translationX: CGFloat, trackWidth: CGFloat) -> Double {
        let width = max(trackWidth, 1)
        return min(max(start + Double(translationX / width), 0), 1)
    }
}

struct ClipScrubInteraction {
    private var startProgress: Double?
    private var startX: CGFloat = 0
    private var lastFraction: Double = 0

    mutating func begin(progress: Double, locationX: CGFloat) -> Double {
        startProgress = progress
        startX = locationX
        lastFraction = progress
        return progress
    }

    mutating func update(locationX: CGFloat, trackWidth: CGFloat) -> Double? {
        guard let startProgress else { return nil }
        lastFraction = ClipScrubTranslation.fraction(
            start: startProgress,
            translationX: locationX - startX,
            trackWidth: trackWidth
        )
        return lastFraction
    }

    mutating func finish(locationX: CGFloat?, trackWidth: CGFloat) -> Double? {
        guard startProgress != nil else { return nil }
        if let locationX {
            _ = update(locationX: locationX, trackWidth: trackWidth)
        }
        startProgress = nil
        return lastFraction
    }
}

struct ClipsSegmentedControl: View {
    let selectedIndex: Int
    let onSelect: (Int) -> Void

    var body: some View {
        ZStack(alignment: .topLeading) {
            Capsule()
                .fill(ClipsPalette.segmented)

            RoundedRectangle(cornerRadius: 16)
                .fill(Color(red: 216 / 255, green: 216 / 255, blue: 216 / 255))
                .frame(width: 96, height: 32)
                .offset(x: selectedIndex == 0 ? 2 : 100, y: 2)
                .animation(.easeInOut(duration: 0.2), value: selectedIndex)

            Text("Clips")
                .font(MavioUI.Typography.inter(MavioUI.Typography.Size.subheadline, weight: .semibold))
                .foregroundStyle(selectedIndex == 0 ? ClipsPalette.background : ClipsPalette.secondary)
                .frame(width: 96, height: 16)
                .position(x: 50, y: 18)
                .animation(.easeInOut(duration: 0.2), value: selectedIndex)

            Text("Summary")
                .font(MavioUI.Typography.inter(MavioUI.Typography.Size.subheadline, weight: .semibold))
                .foregroundStyle(selectedIndex == 1 ? ClipsPalette.background : ClipsPalette.secondary)
                .frame(width: 96, height: 16)
                .position(x: 148, y: 18)
                .animation(.easeInOut(duration: 0.2), value: selectedIndex)

            HStack(spacing: 0) {
                segmentButton(index: 0)
                segmentButton(index: 1)
            }
        }
        .frame(width: 198, height: 36)
        .clipShape(Capsule())
        .anchorPreference(key: ClipsOverlayAnchorKey.self, value: .bounds) {
            ClipsOverlayAnchors(segmentedControl: $0)
        }
    }

    private func segmentButton(index: Int) -> some View {
        Button {
            onSelect(index)
        } label: {
            Color.clear
                .frame(width: 99, height: 36)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct ClipsTimeDivider: View {
    var body: some View {
        ClipsPalette.secondary
            .frame(width: 1, height: 8)
            .padding(.horizontal, 6)
    }
}

struct ClipsDistributionTrack: View {
    let ranges: [PersistedMediaTimeRange]
    let duration: CMTime

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                ClipsPalette.dead

                ForEach(Array(ranges.enumerated()), id: \.offset) { _, persisted in
                    let range = persisted.cmTimeRange
                    let total = duration.seconds
                    let proportionalX = total > 0
                        ? CGFloat(range.start.seconds / total) * geometry.size.width
                        : 0
                    let proportionalWidth = total > 0
                        ? CGFloat(range.duration.seconds / total) * geometry.size.width
                        : 0
                    let displayWidth = min(max(proportionalWidth, 1), geometry.size.width)
                    ClipsPalette.active
                        .frame(width: displayWidth, height: 26)
                        .offset(x: min(proportionalX, max(geometry.size.width - displayWidth, 0)))
                }

                RoundedRectangle(cornerRadius: 4)
                    .strokeBorder(Color.white.opacity(0.2), lineWidth: 1)
            }
            .clipShape(RoundedRectangle(cornerRadius: 4))
        }
        .frame(height: 28)
    }
}

enum ClipTrackStyle {
    case bounded
    case segmented(ranges: [PersistedMediaTimeRange], duration: CMTime)
}

struct ClipPlaybackTrack: View {
    let controller: ClipPlaybackController
    let style: ClipTrackStyle

    var body: some View {
        GeometryReader { geometry in
            let progress = min(max(controller.progress, 0), 1)
            ZStack(alignment: .leading) {
                trackStrip(width: geometry.size.width, progress: progress)
                    .frame(height: 8)
                    .clipShape(RoundedRectangle(cornerRadius: 3))
                    .contentShape(Rectangle())
                    .onTapGesture {}

                ZStack {
                    Circle().fill(Color.white).frame(width: 14, height: 14)
                    Circle().fill(Color(red: 30 / 255, green: 30 / 255, blue: 30 / 255))
                        .frame(width: 12, height: 12)
                    Circle().fill(Color.white).frame(width: 10, height: 10)
                }
                .frame(width: 22, height: 22)
                .contentShape(Rectangle())
                .overlay(
                    ClipScrubGestureTarget(
                        progress: progress,
                        trackWidth: geometry.size.width,
                        onBegin: controller.beginScrubbing,
                        onChange: controller.updateScrubbing,
                        onFinish: controller.endScrubbing
                    )
                )
                .offset(x: CGFloat(progress) * geometry.size.width - 11)
            }
            .frame(height: 22)
            .contentShape(Rectangle())
            .onTapGesture {}
        }
        .frame(height: 22)
    }

    @ViewBuilder
    private func trackStrip(width: CGFloat, progress: Double) -> some View {
        switch style {
        case .bounded:
            ZStack(alignment: .leading) {
                ClipsPalette.track
                Color.white.frame(width: CGFloat(progress) * width)
            }
        case .segmented(let ranges, let duration):
            ZStack(alignment: .leading) {
                ClipsPalette.track
                ForEach(Array(ranges.enumerated()), id: \.offset) { _, persisted in
                    let range = persisted.cmTimeRange
                    let total = duration.seconds
                    let x = total > 0 ? CGFloat(range.start.seconds / total) * width : 0
                    let rawWidth = total > 0 ? CGFloat(range.duration.seconds / total) * width : 0
                    let displayWidth = min(max(rawWidth, 1), width)
                    Color.white
                        .frame(width: displayWidth, height: 8)
                        .offset(x: min(x, max(width - displayWidth, 0)))
                }
            }
        }
    }
}

private struct ClipScrubGestureTarget: UIViewRepresentable {
    let progress: Double
    let trackWidth: CGFloat
    let onBegin: () -> Void
    let onChange: (Double) -> Void
    let onFinish: (Double) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.backgroundColor = .clear
        let recognizer = UILongPressGestureRecognizer(
            target: context.coordinator,
            action: #selector(Coordinator.handle(_:))
        )
        recognizer.minimumPressDuration = 0
        recognizer.allowableMovement = .greatestFiniteMagnitude
        recognizer.cancelsTouchesInView = true
        view.addGestureRecognizer(recognizer)
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {
        context.coordinator.parent = self
    }

    final class Coordinator: NSObject {
        var parent: ClipScrubGestureTarget
        private var interaction = ClipScrubInteraction()

        init(parent: ClipScrubGestureTarget) {
            self.parent = parent
        }

        @objc func handle(_ recognizer: UILongPressGestureRecognizer) {
            let locationX = recognizer.location(in: recognizer.view?.window).x
            switch recognizer.state {
            case .began:
                let fraction = interaction.begin(progress: parent.progress, locationX: locationX)
                parent.onBegin()
                parent.onChange(fraction)
            case .changed:
                if let fraction = interaction.update(
                    locationX: locationX,
                    trackWidth: parent.trackWidth
                ) {
                    parent.onChange(fraction)
                }
            case .ended:
                finish(locationX: locationX)
            case .cancelled, .failed:
                finish(locationX: nil)
            default:
                break
            }
        }

        private func finish(locationX: CGFloat?) {
            guard let fraction = interaction.finish(
                locationX: locationX,
                trackWidth: parent.trackWidth
            ) else { return }
            parent.onFinish(fraction)
        }
    }
}

enum ClipVideoControlMetrics {
    static let iconSize: CGFloat = 14
    static let hitSize: CGFloat = 22
}

struct ClipVideoControls: View {
    let controller: ClipPlaybackController
    let leadingText: String
    let trailingText: String
    let leadingWidth: CGFloat?
    let trackStyle: ClipTrackStyle

    var body: some View {
        ZStack(alignment: .bottom) {
            LinearGradient(
                stops: [
                    .init(color: Color(red: 0.11, green: 0.11, blue: 0.11).opacity(0), location: 0),
                    .init(color: Color(red: 0.11, green: 0.11, blue: 0.11), location: 1)
                ],
                startPoint: UnitPoint(x: 0.5, y: 0),
                endPoint: UnitPoint(x: 1, y: 1)
            )
            .frame(height: 52)
            .allowsHitTesting(false)

            HStack(spacing: 0) {
                Button { controller.togglePlayback() } label: {
                    Group {
                        if controller.isPlaying {
                            Image(MavioUI.Assets.iconClipPause)
                                .resizable()
                                .scaledToFit()
                        } else {
                            Image(MavioUI.Assets.iconClipPlay)
                                .resizable()
                                .scaledToFit()
                        }
                    }
                    .frame(
                        width: ClipVideoControlMetrics.iconSize,
                        height: ClipVideoControlMetrics.iconSize
                    )
                    .frame(
                        width: ClipVideoControlMetrics.hitSize,
                        height: ClipVideoControlMetrics.hitSize
                    )
                }
                .buttonStyle(.plain)

                Text(leadingText)
                    .font(MavioUI.Typography.inter(11))
                    .foregroundStyle(Color.white)
                    .frame(width: leadingWidth, height: 12, alignment: .leading)
                    .fixedSize(horizontal: leadingWidth == nil, vertical: false)
                    .allowsHitTesting(false)
                    .padding(.leading, 4)

                ClipPlaybackTrack(controller: controller, style: trackStyle)
                    .padding(.horizontal, 8)

                Text(trailingText)
                    .font(MavioUI.Typography.inter(11))
                    .foregroundStyle(Color.white)
                    .frame(height: 12)
                    .fixedSize(horizontal: true, vertical: false)
                    .allowsHitTesting(false)
            }
            .frame(height: 22)
            .padding(.leading, 8)
            .padding(.trailing, 12)
            .padding(.bottom, 8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        .opacity(controller.controlsVisible ? 1 : 0)
        .allowsHitTesting(controller.controlsVisible)
        .animation(.easeInOut(duration: 0.2), value: controller.controlsVisible)
    }
}

struct LocalClipThumbnail: View {
    let url: URL
    let contentMode: ContentMode

    @State private var image: UIImage?

    var body: some View {
        ZStack {
            Color.black
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: contentMode)
            }
        }
        .task(id: url) {
            image = UIImage(contentsOfFile: url.path)
        }
    }
}

struct ClipsOverlayAnchors {
    var speedControl: Anchor<CGRect>?
    var segmentedControl: Anchor<CGRect>?
}

struct ClipsOverlayAnchorKey: PreferenceKey {
    static var defaultValue = ClipsOverlayAnchors()

    static func reduce(value: inout ClipsOverlayAnchors, nextValue: () -> ClipsOverlayAnchors) {
        let next = nextValue()
        value.speedControl = next.speedControl ?? value.speedControl
        value.segmentedControl = next.segmentedControl ?? value.segmentedControl
    }
}

struct PlaybackSpeedMenu: View {
    let model: ClipsFeatureModel

    var body: some View {
        VStack(spacing: 0) {
            ForEach([0.5, 0.75, 1.0], id: \.self) { rate in
                Button { model.setPlaybackRate(Float(rate)) } label: {
                    Text(playbackRateText(Float(rate)))
                        .font(MavioUI.Typography.inter(MavioUI.Typography.Size.footnote))
                        .foregroundStyle(ClipsPalette.secondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .frame(height: 27)
            }
        }
        .padding(.vertical, 4)
        .frame(width: ClipsMetrics.speedMenuSize.width, height: ClipsMetrics.speedMenuSize.height)
        .background(ClipsPalette.menu)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay {
            RoundedRectangle(cornerRadius: 8)
                .strokeBorder(Color.white.opacity(0.05), lineWidth: 1)
        }
    }
}

struct MainClipPlayerCard: View {
    let model: ClipsFeatureModel
    let width: CGFloat

    private var videoHeight: CGFloat { ClipsMetrics.videoHeight(width: width) }

    var body: some View {
        ZStack(alignment: .top) {
            RoundedRectangle(cornerRadius: ClipsMetrics.playerRadius)
                .fill(ClipsPalette.surface)
                .frame(height: videoHeight + ClipsMetrics.playerFooterHeight)

            if let clip = model.currentClip {
                video(clip)
                information(clip)
                    .offset(y: videoHeight)
            } else {
                emptyVideo
            }
        }
        .frame(width: width, height: videoHeight + ClipsMetrics.playerFooterHeight)
    }

    private func video(_ clip: AnalysisSessionClip) -> some View {
        ZStack {
            Color.black
            PlayerLayerView(player: model.mainPlayer.player)
                .allowsHitTesting(false)

            if model.isMainSwitching {
                LocalClipThumbnail(url: model.thumbnailURL(for: clip), contentMode: .fit)
                    .allowsHitTesting(false)
            }

            ClipVideoControls(
                controller: model.mainPlayer,
                leadingText: ClipsFormatting.timestamp(clip.sourceRange.cmTimeRange.start),
                trailingText: ClipsFormatting.timestamp(clip.sourceRange.cmTimeRange.end),
                leadingWidth: nil,
                trackStyle: .bounded
            )
        }
        .frame(width: width, height: videoHeight)
        .clipShape(RoundedRectangle(cornerRadius: ClipsMetrics.playerRadius))
        .contentShape(Rectangle())
        .onTapGesture {
            withAnimation(.easeInOut(duration: 0.2)) {
                model.mainPlayer.controlsVisible.toggle()
            }
        }
    }

    private func information(_ clip: AnalysisSessionClip) -> some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Clip \(ClipsFormatting.ordinal(clip.displayOrder))")
                    .font(MavioUI.Typography.inter(13, weight: .medium))
                    .foregroundStyle(Color.white)
                    .frame(height: 16)

                HStack(spacing: 0) {
                    Text(ClipsFormatting.clipDuration(clip.sourceRange.cmTimeRange.duration))
                    ClipsTimeDivider()
                    Text(ClipsFormatting.shots(clip.memberHitIDs.count))
                }
                .font(MavioUI.Typography.inter(11))
                .foregroundStyle(ClipsPalette.secondary)
                .frame(height: 14)
            }
            .padding(.leading, 16)

            Spacer(minLength: 8)

            HStack(spacing: 0) {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        model.isSpeedMenuVisible.toggle()
                    }
                } label: {
                    Text(rateText(model.mainPlayer.playbackRate))
                        .font(MavioUI.Typography.inter(16))
                        .foregroundStyle(ClipsPalette.secondary)
                        .frame(width: 44, height: 44, alignment: .trailing)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .anchorPreference(key: ClipsOverlayAnchorKey.self, value: .bounds) {
                    ClipsOverlayAnchors(speedControl: $0)
                }

                Spacer().frame(width: 18)

                Button(action: model.downloadCurrentClip) {
                    Image(MavioUI.Assets.iconClipDownload)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(.plain)

                Spacer().frame(width: 16)

                Button(action: model.deleteCurrentClip) {
                    Image(MavioUI.Assets.iconClipDelete)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(.plain)
            }
            .padding(.trailing, 16)
        }
        .frame(width: width, height: ClipsMetrics.playerFooterHeight)
    }

    private var emptyVideo: some View {
        VStack(spacing: 8) {
            Image(MavioUI.Assets.iconClipEmptyVideo)
                .resizable()
                .scaledToFit()
                .frame(width: 30, height: 30)
            Text("No clips available")
                .font(MavioUI.Typography.inter(12))
                .foregroundStyle(ClipsPalette.secondary)
                .frame(height: 14)
        }
        .frame(width: width, height: videoHeight)
        .background(Color.black)
        .clipShape(RoundedRectangle(cornerRadius: ClipsMetrics.playerRadius))
    }

    private func rateText(_ rate: Float) -> String {
        playbackRateButtonText(rate)
    }
}

func playbackRateText(_ rate: Float) -> String {
    rate == 1 ? "1x" : String(format: "%gx", rate)
}

func playbackRateButtonText(_ rate: Float) -> String {
    rate == 1 ? "1 x" : String(format: "%g x", rate)
}

struct SelectionSummaryCard: View {
    let model: ClipsFeatureModel
    let width: CGFloat

    private var videoHeight: CGFloat { ClipsMetrics.videoHeight(width: width) }
    private var selected: [AnalysisSessionClip] { model.selectedClips }

    var body: some View {
        ZStack(alignment: .top) {
            RoundedRectangle(cornerRadius: 12)
                .fill(ClipsPalette.surface)
                .frame(height: videoHeight + 56)

            videoRegion
                .frame(width: width, height: videoHeight)
                .compositingGroup()
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .overlay {
                    RoundedRectangle(cornerRadius: 12)
                        .strokeBorder(Color.white.opacity(0.05), lineWidth: 1)
                }

            footer.offset(y: videoHeight)
        }
        .frame(width: width, height: videoHeight + 56)
        .compositingGroup()
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private var videoRegion: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Image(MavioUI.Assets.iconClipSelected)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 12, height: 12)
                Text("\(selected.count) selected")
                    .font(MavioUI.Typography.inter(MavioUI.Typography.Size.footnote))
                    .foregroundStyle(ClipsPalette.secondary)
                    .frame(height: 16)
                Spacer()
            }
            .padding(.leading, 12)
            .frame(height: 32)
            .background(ClipsPalette.surface)
            .overlay(alignment: .bottom) {
                Color.white.opacity(0.05).frame(height: 1)
            }

            ZStack {
                ClipsPalette.selectionContent
                if selected.isEmpty {
                    VStack(spacing: 8) {
                        Image(MavioUI.Assets.iconClipEmptyVideo)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 30, height: 30)
                        Text("Tap clips below to select")
                            .font(MavioUI.Typography.inter(12))
                            .foregroundStyle(ClipsPalette.secondary)
                            .frame(height: 14)
                    }
                    .transition(.opacity)
                } else {
                    previewStrip
                        .transition(.opacity)
                }
            }
            .animation(.easeInOut(duration: 0.2), value: selected.isEmpty)
        }
    }

    private var previewStrip: some View {
        let contentHeight = max(videoHeight - 32, 0)
        let previewHeight = max(contentHeight - 24, 0)
        let previewWidth = (previewHeight * 92 / 121).rounded()
        let iconSize = (previewHeight * 52 / 121).rounded()
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(selected) { clip in
                    ZStack {
                        ClipsPalette.surface
                        Image(MavioUI.Assets.iconClipEmptyVideo)
                            .resizable()
                            .scaledToFit()
                            .frame(width: iconSize, height: iconSize)
                        VStack(alignment: .leading) {
                            Text(ClipsFormatting.ordinal(clip.displayOrder))
                                .font(MavioUI.Typography.inter(14, weight: .semibold))
                                .foregroundStyle(ClipsPalette.secondary)
                                .frame(height: 17)
                            Spacer()
                            Text("\(ClipsFormatting.timestamp(clip.sourceRange.cmTimeRange.start))-\(ClipsFormatting.timestamp(clip.sourceRange.cmTimeRange.end))")
                                .font(MavioUI.Typography.inter(MavioUI.Typography.Size.caption))
                                .foregroundStyle(ClipsPalette.secondary)
                                .frame(height: 14)
                                .minimumScaleFactor(0.75)
                                .lineLimit(1)
                        }
                        .padding(8)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                    }
                    .frame(width: previewWidth, height: previewHeight)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                    .transition(.opacity)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 12)
        }
        .clipped()
    }

    private var footer: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Text(selected.isEmpty ? "Select clips" : "\(selected.count) selected")
                    .font(MavioUI.Typography.inter(13, weight: .medium))
                    .foregroundStyle(Color.white)
                    .frame(height: 16)
                Text(selected.isEmpty ? "Tap clips below" : "\(selectedDuration) total")
                    .font(MavioUI.Typography.inter(11))
                    .foregroundStyle(ClipsPalette.secondary)
                    .frame(height: 14)
            }
            .padding(.leading, 16)

            Spacer(minLength: 8)

            HStack(spacing: 16) {
                actionButton(
                    enabled: !selected.isEmpty,
                    enabledAsset: MavioUI.Assets.iconClipDownload,
                    disabledAsset: MavioUI.Assets.iconClipDownloadDisabled,
                    action: model.downloadSelectedClips
                )
                actionButton(
                    enabled: selected.count >= 2,
                    enabledAsset: MavioUI.Assets.iconClipStitch,
                    disabledAsset: MavioUI.Assets.iconClipStitchDisabled,
                    action: model.stitchSelectedClips
                )
                actionButton(
                    enabled: !selected.isEmpty,
                    enabledAsset: MavioUI.Assets.iconClipDelete,
                    disabledAsset: MavioUI.Assets.iconClipDeleteDisabled,
                    action: model.deleteSelectedClips
                )
            }
            .padding(.trailing, 16)
        }
        .frame(width: width, height: 56)
    }

    private var selectedDuration: String {
        let duration = selected.reduce(CMTime.zero) {
            CMTimeAdd($0, $1.sourceRange.cmTimeRange.duration)
        }
        return ClipsFormatting.timestamp(duration)
    }

    private func actionButton(
        enabled: Bool,
        enabledAsset: String,
        disabledAsset: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            ZStack {
                Image(disabledAsset)
                    .resizable()
                    .scaledToFit()
                    .opacity(enabled ? 0 : 1)
                Image(enabledAsset)
                    .resizable()
                    .scaledToFit()
                    .opacity(enabled ? 1 : 0)
            }
            .frame(width: 24, height: 24)
            .animation(.easeInOut(duration: 0.2), value: enabled)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }
}
