import CoreML
import Foundation
import MavioTennisCore

public struct CoreMLSoundModelLoader: Sendable {
    public init() {}

    public func modelResourceURL() throws -> URL {
        let resourceName = "BallHitAudioClassifier"
        let candidates = [
            Bundle.module.url(forResource: resourceName, withExtension: "mlmodelc"),
            Bundle.module.url(forResource: resourceName, withExtension: "mlmodelc", subdirectory: "Models"),
            Bundle.module.url(forResource: resourceName, withExtension: "mlmodel"),
            Bundle.module.url(forResource: resourceName, withExtension: "mlmodel", subdirectory: "Models"),
            Bundle.module.resourceURL?.appendingPathComponent("\(resourceName).mlmodelc"),
            Bundle.module.resourceURL?.appendingPathComponent("Models/\(resourceName).mlmodelc"),
            Bundle.module.resourceURL?.appendingPathComponent("\(resourceName).mlmodel"),
            Bundle.module.resourceURL?.appendingPathComponent("Models/\(resourceName).mlmodel")
        ]

        if let modelURL = candidates.compactMap({ $0 }).first(where: { FileManager.default.fileExists(atPath: $0.path) }) {
            return modelURL
        }

        throw TennisAnalysisError.modelResourceMissing("\(resourceName).mlmodel")
    }

    public func loadModel() throws -> MLModel {
        guard #available(macOS 10.14, iOS 12.0, *) else {
            throw TennisAnalysisError.modelLoadFailed("CoreML model loading requires macOS 10.14 or iOS 12.0.")
        }

        return try loadModel(configuration: MLModelConfiguration())
    }

    @available(macOS 10.14, iOS 12.0, *)
    public func loadModel(configuration: MLModelConfiguration) throws -> MLModel {
        let modelURL = try modelResourceURL()

        do {
            let loadableURL: URL
            if modelURL.pathExtension == "mlmodel" {
                loadableURL = try MLModel.compileModel(at: modelURL)
            } else {
                loadableURL = modelURL
            }

            return try MLModel(contentsOf: loadableURL, configuration: configuration)
        } catch {
            throw TennisAnalysisError.modelLoadFailed(error.localizedDescription)
        }
    }
}
