import Foundation
import Observation
import PhotosUI
import SwiftUI

enum PhotoVideoImportError: Error {
    case missingTransferredFile
}

@MainActor
@Observable
final class PhotoVideoImporter {
    private(set) var fractionCompleted = 0.0
    private(set) var isImporting = false

    @ObservationIgnored private var activeProgress: Progress?
    @ObservationIgnored private var progressObservation: NSKeyValueObservation?

    func importVideo(from item: PhotosPickerItem) async throws -> URL {
        isImporting = true
        fractionCompleted = 0
        defer {
            isImporting = false
            activeProgress = nil
            progressObservation = nil
        }

        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                let progress = item.loadTransferable(type: ImportedVideo.self) { result in
                    Task { @MainActor in
                        switch result {
                        case .success(let video):
                            if let video {
                                self.fractionCompleted = 1
                                continuation.resume(returning: video.temporaryURL)
                            } else {
                                continuation.resume(throwing: PhotoVideoImportError.missingTransferredFile)
                            }
                        case .failure(let error):
                            continuation.resume(throwing: error)
                        }
                    }
                }
                activeProgress = progress
                progressObservation = progress.observe(
                    \.fractionCompleted,
                    options: [.initial, .new]
                ) { progress, _ in
                    Task { @MainActor in
                        self.fractionCompleted = min(max(progress.fractionCompleted, 0), 1)
                    }
                }
            }
        } onCancel: {
            Task { @MainActor [weak self] in self?.cancel() }
        }
    }

    func cancel() {
        activeProgress?.cancel()
    }
}
