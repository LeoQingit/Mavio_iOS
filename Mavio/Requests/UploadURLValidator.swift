import Foundation
import MavioNetwork

enum UploadURLValidator {
    static func validate(_ url: URL, host expectedHost: String) throws {
        try ExternalDestination.https(url, allowedHosts: [expectedHost])

        guard
              let path = URLComponents(url: url, resolvingAgainstBaseURL: false)?.percentEncodedPath,
              isValidUploadPath(path) else {
            throw NetworkError.invalidURL
        }
    }

    private static func isValidUploadPath(_ path: String) -> Bool {
        guard path == "/upload" || path.hasPrefix("/upload/") else {
            return false
        }
        guard NetworkPathSafety.isTraversalSafe(path) else {
            return false
        }

        return path
            .split(separator: "/", omittingEmptySubsequences: true)
            .allSatisfy { encodedSegment in
                guard let segment = String(encodedSegment).removingPercentEncoding else {
                    return false
                }

                return segment.unicodeScalars.allSatisfy { scalar in
                    scalar.value >= 0x20 && scalar.value != 0x7f
                }
            }
    }
}
