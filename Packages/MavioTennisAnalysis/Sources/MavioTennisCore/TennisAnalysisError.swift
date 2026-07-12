import Foundation

public enum TennisAnalysisError: Error, Equatable, LocalizedError {
    case modelResourceMissing(String)
    case modelLoadFailed(String)
    case noAudioTrack
    case noVideoTrack
    case noHitsDetected
    case invalidAssetDuration
    case exportSessionUnavailable
    case exportFailed(String)
    case audioReadingFailed(String)

    public var errorDescription: String? {
        switch self {
        case .modelResourceMissing(let name):
            return "Missing model resource: \(name)"
        case .modelLoadFailed(let message):
            return "Failed to load Core ML model: \(message)"
        case .noAudioTrack:
            return "The source video has no audio track."
        case .noVideoTrack:
            return "The source asset has no video track."
        case .noHitsDetected:
            return "No tennis ball-hit sounds were detected."
        case .invalidAssetDuration:
            return "The source asset duration is invalid."
        case .exportSessionUnavailable:
            return "Unable to create an AVAssetExportSession."
        case .exportFailed(let message):
            return "Video export failed: \(message)"
        case .audioReadingFailed(let message):
            return "Audio reading failed: \(message)"
        }
    }
}
