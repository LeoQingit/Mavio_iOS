import Foundation
import MavioNetwork

public enum GCSEndpoints {
    public static func checkUploadRange(
        url: URL,
        size: Int64
    ) throws -> Endpoint<GCSCheckUploadRangeResponse> {
        try GCSUploadURLValidator.validate(url)
        guard size >= 0 else {
            throw NetworkError.invalidRequest(reason: "Upload file size must be non-negative.")
        }
        return try makeCheckUploadRange(url: url, size: size)
    }

    private static func makeCheckUploadRange(
        url: URL,
        size: Int64
    ) throws -> Endpoint<GCSCheckUploadRangeResponse> {
        Endpoint(
            destination: .external(try ExternalDestination.https(
                url,
                allowedHosts: GCSUploadURLValidator.allowedHosts
            )),
            method: .put,
            headers: [
                "Content-Length": "0",
                "Content-Range": "bytes */\(size)"
            ],
            task: .uploadData(
                Data(),
                options: UploadOptions(timeoutProfile: .uploadOptimized)
            ),
            acceptableStatusCodes: .success.adding(HTTPStatusCode.permanentRedirect.rawValue),
            responseDecoder: .custom { response, data in
                if response.httpStatusCode == .ok || response.httpStatusCode == .created {
                    return GCSCheckUploadRangeResponse(status: .complete(size: size))
                }

                guard response.httpStatusCode == .permanentRedirect else {
                    throw NetworkError.invalidResponse
                }

                guard data.isEmpty else {
                    throw NetworkError.invalidResponse
                }

                guard let range = response.value(forHTTPHeaderField: "Range") else {
                    return GCSCheckUploadRangeResponse(status: .nonePersisted)
                }

                return GCSCheckUploadRangeResponse(status: .incomplete(
                    range: try GCSUploadRangeParser.persistedRange(from: range, size: size)
                ))
            }
        )
    }
}

public enum GCSUploadRangeStatus: Codable, Equatable, Sendable {
    case incomplete(range: String)
    case complete(size: Int64)
    case nonePersisted
}

public struct GCSCheckUploadRangeResponse: Codable, Equatable, Sendable {
    public let status: GCSUploadRangeStatus

    public var range: String? {
        guard case .incomplete(let range) = status else {
            return nil
        }

        return range
    }

    public var uploadedBytes: Int64 {
        switch status {
        case .incomplete(let range):
            guard let endByte = range.split(separator: "-").last,
              let end = Int64(endByte) else {
                return 0
            }

            return end + 1
        case .complete(let size):
            return size
        case .nonePersisted:
            return 0
        }
    }

    public init(range: String?) {
        if let range {
            self.status = .incomplete(range: range)
        } else {
            self.status = .nonePersisted
        }
    }

    public init(status: GCSUploadRangeStatus) {
        self.status = status
    }
}

private enum GCSUploadURLValidator {
    static let allowedHosts = ["storage.googleapis.com"]

    static func validate(_ url: URL) throws {
        try UploadURLValidator.validate(url, host: allowedHosts[0])
    }
}

private enum GCSUploadRangeParser {
    static func persistedRange(from header: String, size: Int64) throws -> String {
        let prefix = "bytes="
        guard header.hasPrefix(prefix) else {
            throw NetworkError.invalidResponse
        }

        let range = header.dropFirst(prefix.count)
        let bounds = range.split(separator: "-", omittingEmptySubsequences: false)
        guard bounds.count == 2,
              bounds[0] == "0",
              bounds[1].allSatisfy(\.isNumber),
              let end = Int64(bounds[1]),
              end >= 0,
              end < size else {
            throw NetworkError.invalidResponse
        }

        return "0-\(end)"
    }
}
