import AVFoundation
import Observation
import SwiftUI
import UIKit

@MainActor
@Observable
final class ClipPlaybackController {
    let player: AVPlayer
    private(set) var range = CMTimeRange(start: .zero, duration: .zero)
    private(set) var currentTime = CMTime.zero
    private(set) var isPlaying = false
    private(set) var isReady = false
    private(set) var hasFailed = false
    var controlsVisible = true
    var playbackRate: Float = 1

    @ObservationIgnored private var periodicObserver: Any?
    @ObservationIgnored private var boundaryObserver: Any?
    @ObservationIgnored private var statusObservation: NSKeyValueObservation?
    @ObservationIgnored private var notificationTokens: [NSObjectProtocol] = []
    @ObservationIgnored private var seekGeneration = 0
    @ObservationIgnored private var wasPlayingBeforeScrub = false
    @ObservationIgnored private var isScrubbing = false

    init(sourceURL: URL) {
        player = AVPlayer(url: sourceURL)
        player.actionAtItemEnd = .pause
        player.automaticallyWaitsToMinimizeStalling = true
        installObservers()
    }

    deinit {
        if let periodicObserver { player.removeTimeObserver(periodicObserver) }
        if let boundaryObserver { player.removeTimeObserver(boundaryObserver) }
        statusObservation = nil
        notificationTokens.forEach(NotificationCenter.default.removeObserver)
    }

    var progress: Double {
        let duration = range.duration.seconds
        guard duration > 0 else { return 0 }
        return min(max((currentTime.seconds - range.start.seconds) / duration, 0), 1)
    }

    func configure(
        range newRange: CMTimeRange,
        position: CMTime? = nil,
        rate: Float = 1,
        autoplay: Bool = false
    ) async {
        seekGeneration += 1
        let generation = seekGeneration
        pause()
        removeBoundaryObserver()
        range = newRange
        playbackRate = rate
        controlsVisible = true
        let target = clamped(position ?? newRange.start)
        currentTime = target
        guard await exactSeek(to: target), generation == seekGeneration else { return }
        installBoundaryObserver()
        if autoplay {
            play()
        }
    }

    func togglePlayback() {
        isPlaying ? pause() : play()
    }

    func play() {
        guard range.duration.seconds > 0 else { return }
        controlsVisible = true
        if CMTimeCompare(currentTime, range.end) >= 0 {
            Task { [weak self] in
                guard let self else { return }
                _ = await self.exactSeek(to: self.range.start)
                self.currentTime = self.range.start
                self.player.playImmediately(atRate: self.playbackRate)
                self.isPlaying = true
            }
            return
        }
        player.playImmediately(atRate: playbackRate)
        isPlaying = true
    }

    func pause(showControls: Bool = false) {
        player.pause()
        isPlaying = false
        if showControls {
            controlsVisible = true
        }
    }

    func setRate(_ rate: Float) {
        playbackRate = rate
        if isPlaying {
            player.rate = rate
        }
    }

    func beginScrubbing() {
        guard !isScrubbing else { return }
        isScrubbing = true
        wasPlayingBeforeScrub = isPlaying
        pause(showControls: true)
    }

    func updateScrubbing(fraction: Double) {
        guard isScrubbing else { return }
        let target = time(at: fraction)
        currentTime = target
        player.seek(
            to: target,
            toleranceBefore: CMTime(seconds: 0.1, preferredTimescale: 600),
            toleranceAfter: CMTime(seconds: 0.1, preferredTimescale: 600)
        )
    }

    func endScrubbing(fraction: Double) {
        guard isScrubbing else { return }
        isScrubbing = false
        let shouldResume = wasPlayingBeforeScrub
        let target = time(at: fraction)
        currentTime = target
        Task { [weak self] in
            guard let self else { return }
            _ = await self.exactSeek(to: target)
            if shouldResume {
                self.play()
            }
        }
    }

    func seekPaused(to time: CMTime) async {
        pause(showControls: true)
        let target = clamped(time)
        currentTime = target
        _ = await exactSeek(to: target)
    }

    func invalidate() {
        seekGeneration += 1
        pause()
        removeBoundaryObserver()
        if let periodicObserver {
            player.removeTimeObserver(periodicObserver)
            self.periodicObserver = nil
        }
        statusObservation = nil
        notificationTokens.forEach(NotificationCenter.default.removeObserver)
        notificationTokens.removeAll()
    }

    private func installObservers() {
        periodicObserver = player.addPeriodicTimeObserver(
            forInterval: CMTime(value: 1, timescale: 30),
            queue: .main
        ) { [weak self] time in
            Task { @MainActor in
                guard let self, !self.isScrubbing else { return }
                self.currentTime = self.clamped(time)
                self.isPlaying = self.player.timeControlStatus == .playing
            }
        }

        statusObservation = player.currentItem?.observe(\.status, options: [.initial, .new]) { [weak self] item, _ in
            Task { @MainActor in
                self?.isReady = item.status == .readyToPlay
                self?.hasFailed = item.status == .failed
            }
        }

        let center = NotificationCenter.default
        notificationTokens.append(center.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.pause(showControls: true) }
        })
        notificationTokens.append(center.addObserver(
            forName: AVAudioSession.routeChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let raw = notification.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
                  AVAudioSession.RouteChangeReason(rawValue: raw) == .oldDeviceUnavailable else { return }
            Task { @MainActor in self?.pause(showControls: true) }
        })
    }

    private func installBoundaryObserver() {
        guard range.duration.seconds > 0 else { return }
        boundaryObserver = player.addBoundaryTimeObserver(
            forTimes: [NSValue(time: range.end)],
            queue: .main
        ) { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                self.pause(showControls: true)
                self.currentTime = self.range.start
                _ = await self.exactSeek(to: self.range.start)
            }
        }
    }

    private func removeBoundaryObserver() {
        if let boundaryObserver {
            player.removeTimeObserver(boundaryObserver)
            self.boundaryObserver = nil
        }
    }

    private func exactSeek(to time: CMTime) async -> Bool {
        await withCheckedContinuation { continuation in
            player.seek(to: time, toleranceBefore: .zero, toleranceAfter: .zero) { finished in
                continuation.resume(returning: finished)
            }
        }
    }

    private func clamped(_ time: CMTime) -> CMTime {
        CMTimeMinimum(CMTimeMaximum(time, range.start), range.end)
    }

    private func time(at fraction: Double) -> CMTime {
        let clampedFraction = min(max(fraction, 0), 1)
        return CMTimeAdd(
            range.start,
            CMTimeMultiplyByFloat64(range.duration, multiplier: clampedFraction)
        )
    }
}

struct PlayerLayerView: UIViewRepresentable {
    let player: AVPlayer

    func makeUIView(context: Context) -> PlayerView {
        let view = PlayerView()
        view.playerLayer.player = player
        return view
    }

    func updateUIView(_ uiView: PlayerView, context: Context) {
        uiView.playerLayer.player = player
    }

    final class PlayerView: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }

        var playerLayer: AVPlayerLayer {
            layer as! AVPlayerLayer
        }

        override init(frame: CGRect) {
            super.init(frame: frame)
            backgroundColor = .black
            playerLayer.videoGravity = .resizeAspect
        }

        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }
    }
}
