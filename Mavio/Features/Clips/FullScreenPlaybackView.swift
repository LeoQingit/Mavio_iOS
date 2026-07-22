import AVFoundation
import SwiftUI

enum FullScreenPlaybackLayout {
    static let closeIconSize: CGFloat = 24
    static let closeButtonHitSize: CGFloat = 44
    static let closeButtonTopGap: CGFloat = 20

    static func closeButtonCenterY(playerBottom: CGFloat) -> CGFloat {
        playerBottom + closeButtonTopGap + closeButtonHitSize / 2
    }
}

struct FullScreenPlaybackView: View {
    let request: ClipsOverlayRequest
    let session: AnalysisSession
    let sourceURL: URL
    let onDismiss: () -> Void
    let onFailure: () -> Void
    private let preparesPlayback: Bool
    private let currentTimeWidth: CGFloat

    @State private var controller: ClipPlaybackController
    @Environment(\.scenePhase) private var scenePhase

    init(
        request: ClipsOverlayRequest,
        session: AnalysisSession,
        sourceURL: URL,
        onDismiss: @escaping () -> Void,
        onFailure: @escaping () -> Void,
        preparesPlayback: Bool = true
    ) {
        self.request = request
        self.session = session
        self.sourceURL = sourceURL
        self.onDismiss = onDismiss
        self.onFailure = onFailure
        self.preparesPlayback = preparesPlayback
        currentTimeWidth = ClipsMetrics.maximumTimestampWidth(duration: session.originalDuration.cmTime)
        _controller = State(initialValue: ClipPlaybackController(sourceURL: sourceURL))
    }

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width - 48
            let height = ClipsMetrics.videoHeight(width: width)
            let playerCenterY = geometry.size.height / 2
            let playerTop = playerCenterY - height / 2
            let playerBottom = playerCenterY + height / 2

            ZStack {
                titleRow
                    .frame(width: width, height: 18)
                    .position(x: geometry.size.width / 2, y: playerTop - 16 - 9)

                videoPlayer
                    .frame(width: width, height: height)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .position(x: geometry.size.width / 2, y: playerCenterY)

                Button {
                    controller.pause(showControls: true)
                    onDismiss()
                } label: {
                    Image(MavioUI.Assets.iconFullScreenClose)
                        .resizable()
                        .scaledToFit()
                        .frame(
                            width: FullScreenPlaybackLayout.closeIconSize,
                            height: FullScreenPlaybackLayout.closeIconSize
                        )
                        .frame(
                            width: FullScreenPlaybackLayout.closeButtonHitSize,
                            height: FullScreenPlaybackLayout.closeButtonHitSize
                        )
                }
                .buttonStyle(.plain)
                .position(
                    x: geometry.size.width / 2,
                    y: FullScreenPlaybackLayout.closeButtonCenterY(playerBottom: playerBottom)
                )
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .ignoresSafeArea()
        .task {
            if preparesPlayback { await preparePlayback() }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active {
                controller.pause(showControls: true)
            }
        }
        .onDisappear {
            controller.invalidate()
        }
    }

    private var titleRow: some View {
        HStack(spacing: 8) {
            Text(title)
                .font(MavioUI.Typography.inter(15, weight: .medium))
                .foregroundStyle(Color.white)
                .frame(height: 18)
                .lineLimit(1)
                .truncationMode(.tail)

            Spacer(minLength: 0)

            Text(metadata)
                .font(MavioUI.Typography.inter(isOriginal ? 11 : 13))
                .foregroundStyle(ClipsPalette.secondary)
                .frame(height: isOriginal ? 14 : 16)
                .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, 8)
    }

    private var videoPlayer: some View {
        ZStack {
            Color.black
            PlayerLayerView(player: controller.player)
                .allowsHitTesting(false)
            ClipVideoControls(
                controller: controller,
                leadingText: leadingTime,
                trailingText: trailingTime,
                leadingWidth: isOriginal
                    ? currentTimeWidth
                    : nil,
                trackStyle: trackStyle
            )
        }
        .contentShape(Rectangle())
        .onTapGesture {
            withAnimation(.easeInOut(duration: 0.2)) {
                controller.controlsVisible.toggle()
            }
        }
    }

    private var isOriginal: Bool {
        if case .original = request { return true }
        return false
    }

    private var requestedClip: AnalysisSessionClip? {
        if case .clip(let clip) = request { return clip }
        return nil
    }

    private var title: String {
        if let clip = requestedClip {
            return "Clip \(ClipsFormatting.ordinal(clip.displayOrder)) • \(ClipsFormatting.shots(clip.memberHitIDs.count))"
        }
        return "Full Video"
    }

    private var metadata: String {
        if let clip = requestedClip {
            return ClipsFormatting.compactDuration(clip.sourceRange.cmTimeRange.duration)
        }
        return "\(ClipsFormatting.timestamp(session.originalDuration.cmTime)) | Original footage"
    }

    private var leadingTime: String {
        if let clip = requestedClip {
            return ClipsFormatting.timestamp(clip.sourceRange.cmTimeRange.start)
        }
        return ClipsFormatting.timestamp(controller.currentTime)
    }

    private var trailingTime: String {
        if let clip = requestedClip {
            return ClipsFormatting.timestamp(clip.sourceRange.cmTimeRange.end)
        }
        return ClipsFormatting.timestamp(session.originalDuration.cmTime)
    }

    private var trackStyle: ClipTrackStyle {
        isOriginal
            ? .segmented(ranges: session.keepRanges, duration: session.originalDuration.cmTime)
            : .bounded
    }

    private func preparePlayback() async {
        guard FileManager.default.fileExists(atPath: sourceURL.path) else {
            onFailure()
            return
        }
        let range = requestedClip?.sourceRange.cmTimeRange
            ?? CMTimeRange(start: .zero, duration: session.originalDuration.cmTime)
        await controller.configure(
            range: range,
            position: range.start,
            rate: 1,
            autoplay: false
        )
        do {
            try await Task.sleep(for: .milliseconds(200))
            while !controller.isReady && !controller.hasFailed {
                try await Task.sleep(for: .milliseconds(50))
            }
            guard !controller.hasFailed else {
                onFailure()
                return
            }
            guard scenePhase == .active else { return }
            controller.play()
        } catch is CancellationError {
            return
        } catch {
            onFailure()
        }
    }
}
