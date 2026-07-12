import CoreTransferable
import Foundation
import UniformTypeIdentifiers

struct ImportedVideo: Transferable, Sendable {
    let temporaryURL: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .movie) { received in
            let fileExtension = received.file.pathExtension.isEmpty
                ? "mov"
                : received.file.pathExtension
            let destination = FileManager.default.temporaryDirectory
                .appendingPathComponent("mavio-import-\(UUID().uuidString)")
                .appendingPathExtension(fileExtension)
            try FileManager.default.copyItem(at: received.file, to: destination)
            return ImportedVideo(temporaryURL: destination)
        }
    }
}
