import AVFoundation
import CoreMedia
import Foundation
import MavioTennisCore

struct AssetAudioBufferReader {
    let targetSampleRate: Double

    init(targetSampleRate: Double = 16_000) {
        self.targetSampleRate = targetSampleRate
    }

    func readBuffers(
        from url: URL,
        onBuffer: (AVAudioPCMBuffer, CMTime) throws -> Void
    ) async throws {
        try await readBuffers(
            from: AVURLAsset(url: url),
            onProcessedAudioTime: { _ in },
            onBuffer: onBuffer
        )
    }

    func readBuffers(
        from url: URL,
        onProcessedAudioTime: (CMTime) -> Void,
        onBuffer: (AVAudioPCMBuffer, CMTime) throws -> Void
    ) async throws {
        try await readBuffers(
            from: AVURLAsset(url: url),
            onProcessedAudioTime: onProcessedAudioTime,
            onBuffer: onBuffer
        )
    }

    func readBuffers(
        from asset: AVAsset,
        onBuffer: (AVAudioPCMBuffer, CMTime) throws -> Void
    ) async throws {
        try await readBuffers(
            from: asset,
            onProcessedAudioTime: { _ in },
            onBuffer: onBuffer
        )
    }

    func readBuffers(
        from asset: AVAsset,
        onProcessedAudioTime: (CMTime) -> Void,
        onBuffer: (AVAudioPCMBuffer, CMTime) throws -> Void
    ) async throws {
        guard let audioTrack = try await asset.loadTracks(withMediaType: .audio).first else {
            throw TennisAnalysisError.audioTrackNotFound
        }

        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(
            track: audioTrack,
            outputSettings: [
                AVFormatIDKey: kAudioFormatLinearPCM,
                AVSampleRateKey: targetSampleRate,
                AVNumberOfChannelsKey: 1,
                AVLinearPCMBitDepthKey: 32,
                AVLinearPCMIsFloatKey: true,
                AVLinearPCMIsBigEndianKey: false,
                AVLinearPCMIsNonInterleaved: false
            ]
        )
        output.alwaysCopiesSampleData = false

        guard reader.canAdd(output) else {
            throw TennisAnalysisError.audioReadingFailed("Unable to add audio reader output.")
        }

        reader.add(output)

        guard reader.startReading() else {
            throw TennisAnalysisError.audioReadingFailed(reader.error?.localizedDescription ?? "Unable to start reading.")
        }

        while let sampleBuffer = output.copyNextSampleBuffer() {
            try Task.checkCancellation()
            if CMSampleBufferGetNumSamples(sampleBuffer) == 0 {
                continue
            }
            let pcmBuffer = try makePCMBuffer(from: sampleBuffer)
            let presentationTime = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
            try onBuffer(pcmBuffer, presentationTime)
            onProcessedAudioTime(presentationTime)
        }

        if reader.status == .cancelled || Task.isCancelled {
            throw CancellationError()
        }
        if reader.status == .failed {
            throw TennisAnalysisError.audioReadingFailed(reader.error?.localizedDescription ?? "Reader failed.")
        }
    }

    private func makePCMBuffer(from sampleBuffer: CMSampleBuffer) throws -> AVAudioPCMBuffer {
        guard let formatDescription = CMSampleBufferGetFormatDescription(sampleBuffer) else {
            throw TennisAnalysisError.audioReadingFailed("Unable to read audio sample format description.")
        }

        let format = AVAudioFormat(cmAudioFormatDescription: formatDescription)
        let sampleCount = AVAudioFrameCount(CMSampleBufferGetNumSamples(sampleBuffer))
        guard let pcmBuffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: sampleCount) else {
            throw TennisAnalysisError.audioReadingFailed("Unable to create PCM buffer for \(sampleCount) audio frames.")
        }

        pcmBuffer.frameLength = sampleCount
        let status = CMSampleBufferCopyPCMDataIntoAudioBufferList(
            sampleBuffer,
            at: 0,
            frameCount: Int32(sampleCount),
            into: pcmBuffer.mutableAudioBufferList
        )

        guard status == noErr else {
            throw TennisAnalysisError.audioReadingFailed("Unable to copy PCM audio data. OSStatus: \(status).")
        }

        return pcmBuffer
    }
}
