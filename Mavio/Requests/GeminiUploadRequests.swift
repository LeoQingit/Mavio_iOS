import Foundation
import MavioNetwork

public enum GeminiUploadConfig {
    public static let uploadBaseURL = "https://generativelanguage.googleapis.com/upload/v1beta/files"
}

public enum GeminiUploadEndpoints {
    public static func directInit(
        apiKey: String,
        fileSize: Int,
        mimeType: String,
        displayName: String
    ) throws -> Endpoint<GeminiUploadInitResponse> {
        try validateFileSize(fileSize)
        return Endpoint(
            destination: .external(try ExternalDestination.https(
                URL(string: GeminiUploadConfig.uploadBaseURL)!,
                allowedHosts: GeminiUploadURLValidator.allowedHosts
            )),
            method: .post,
            headers: initHeaders(fileSize: fileSize, mimeType: mimeType).merging([
                "x-goog-api-key": apiKey
            ]) { _, new in new },
            task: .body(.json(GeminiUploadInitRequestBody(
                file: GeminiFileInfo(displayName: displayName)
            ))),
            responseDecoder: uploadHeaderDecoder()
        )
    }

    public static func forwardedInit(
        path: MavioPath,
        fileSize: Int,
        mimeType: String,
        displayName: String,
        auth: MavioAuthPolicy = .refreshable
    ) throws -> Endpoint<GeminiUploadInitResponse> {
        try validateFileSize(fileSize)
        return Endpoint(
            destination: .mavio(path: path, auth: auth),
            method: .post,
            headers: initHeaders(fileSize: fileSize, mimeType: mimeType),
            task: .body(.json(GeminiUploadInitRequestBody(
                file: GeminiFileInfo(displayName: displayName)
            ))),
            replayPolicy: .replaySafe,
            transportRetryPolicy: .disabled,
            responseDecoder: uploadHeaderDecoder()
        )
    }

    /// Memory-backed small-payload upload API. This overload keeps bytes in process memory.
    /// Large Gemini uploads should use the file-backed `directFileUpload(uploadURL:fileURL:)` overload.
    public static func directFileUpload(
        uploadURL: URL,
        fileData: Data
    ) throws -> Endpoint<GeminiFileUploadResponse> {
        try GeminiUploadURLValidator.validate(uploadURL)
        return try makeDirectFileUpload(
            uploadURL: uploadURL,
            contentLength: fileData.count,
            task: .uploadData(
                fileData,
                options: UploadOptions(timeoutProfile: .largeFileUploadOptimized)
            )
        )
    }

    public static func directFileUpload(
        uploadURL: URL,
        fileURL: URL
    ) throws -> Endpoint<GeminiFileUploadResponse> {
        try GeminiUploadURLValidator.validate(uploadURL)
        let fileSize = try uploadFileSize(fileURL)
        return try makeDirectFileUpload(
            uploadURL: uploadURL,
            contentLength: fileSize,
            task: .uploadFile(
                fileURL,
                options: UploadOptions(
                    expectedFileSize: Int64(fileSize),
                    timeoutProfile: .largeFileUploadOptimized
                )
            )
        )
    }

    private static func validateFileSize(_ fileSize: Int) throws {
        guard fileSize >= 0 else {
            throw NetworkError.invalidRequest(reason: "Upload file size must be non-negative.")
        }
    }

    private static func uploadFileSize(_ fileURL: URL) throws -> Int {
        let fileManager = FileManager.default
        let attributes: [FileAttributeKey: Any]
        do {
            attributes = try fileManager.attributesOfItem(atPath: fileURL.path)
        } catch {
            if !fileManager.fileExists(atPath: fileURL.path) {
                throw NetworkError.fileNotFound(fileURL.path)
            }
            throw NetworkError.invalidRequest(reason: "Upload file attributes are unavailable.")
        }

        guard attributes[.type] as? FileAttributeType == .typeRegular else {
            throw NetworkError.invalidRequest(reason: "Upload file must be a regular file.")
        }

        guard let size = attributes[.size] as? NSNumber else {
            throw NetworkError.invalidRequest(reason: "Upload file size is unavailable.")
        }

        guard size.uint64Value <= UInt64(Int.max) else {
            throw NetworkError.invalidRequest(reason: "Upload file size is too large.")
        }

        return Int(size.uint64Value)
    }

    private static func makeDirectFileUpload(
        uploadURL: URL,
        contentLength: Int,
        task: NetworkTask,
        replayPolicy: EndpointReplayPolicy = .automatic
    ) throws -> Endpoint<GeminiFileUploadResponse> {
        Endpoint(
            destination: .external(try ExternalDestination.https(
                uploadURL,
                allowedHosts: GeminiUploadURLValidator.allowedHosts
            )),
            method: .post,
            headers: [
                "Content-Length": "\(contentLength)",
                "X-Goog-Upload-Offset": "0",
                "X-Goog-Upload-Command": "upload, finalize"
            ],
            task: task,
            replayPolicy: replayPolicy,
            transportRetryPolicy: .disabled,
            responseDecoder: .json()
        )
    }

    private static func initHeaders(fileSize: Int, mimeType: String) -> [String: String] {
        [
            "X-Goog-Upload-Protocol": "resumable",
            "X-Goog-Upload-Command": "start",
            "X-Goog-Upload-Header-Content-Length": "\(fileSize)",
            "X-Goog-Upload-Header-Content-Type": mimeType,
            "Content-Type": "application/json"
        ]
    }

    private static func uploadHeaderDecoder() -> ResponseDecoder<GeminiUploadInitResponse> {
        .custom { response, _ in
            guard let uploadURL = GeminiUploadInitResponse.uploadURL(from: response),
                  let url = URL(string: uploadURL) else {
                throw NetworkError.invalidResponse
            }
            try GeminiUploadURLValidator.validate(url)

            return GeminiUploadInitResponse(uploadURL: uploadURL)
        }
    }
}

private enum GeminiUploadURLValidator {
    static let allowedHosts = ["generativelanguage.googleapis.com"]

    static func validate(_ url: URL) throws {
        try UploadURLValidator.validate(url, host: allowedHosts[0])
    }
}

public struct GeminiUploadInitRequestBody: Codable, Sendable {
    public let file: GeminiFileInfo

    public init(file: GeminiFileInfo) {
        self.file = file
    }
}

public struct GeminiFileInfo: Codable, Sendable {
    public let displayName: String

    public init(displayName: String) {
        self.displayName = displayName
    }

    enum CodingKeys: String, CodingKey {
        case displayName = "display_name"
    }
}

public struct GeminiUploadInitResponse: Decodable, Equatable, Sendable {
    public let uploadURL: String?

    public init(uploadURL: String?) {
        self.uploadURL = uploadURL
    }

    enum CodingKeys: String, CodingKey {
        case uploadURL = "upload_url"
    }
}

public extension GeminiUploadInitResponse {
    static func uploadURL(from httpResponse: HTTPURLResponse) -> String? {
        httpResponse.value(forHTTPHeaderField: "x-goog-upload-url")
    }
}

public struct GeminiFileUploadResponse: Decodable, Equatable, Sendable {
    public let file: GeminiFileUploadInfo?

    public init(file: GeminiFileUploadInfo?) {
        self.file = file
    }
}

public struct GeminiFileUploadInfo: Decodable, Equatable, Sendable {
    public let name: String?
    public let mimeType: String?
    public let sizeBytes: String?

    public init(name: String?, mimeType: String?, sizeBytes: String?) {
        self.name = name
        self.mimeType = mimeType
        self.sizeBytes = sizeBytes
    }
}
