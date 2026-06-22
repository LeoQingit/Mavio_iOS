import Foundation
import MavioNetwork
import OSLog

public struct AppNetworkLogger: MavioNetwork.NetworkLogging {
    private let logger: Logger

    public init(
        subsystem: String = Bundle.main.bundleIdentifier ?? "com.mavio.app",
        category: String = "network"
    ) {
        self.logger = Logger(subsystem: subsystem, category: category)
    }

    public func log(_ event: NetworkObservationEvent) {
        let requestID = event.requestID
        let method = event.request.method
        let scheme = event.request.url.scheme
        let host = event.request.url.host
        let port = event.request.url.port.map(String.init) ?? ""
        let pathSegments = String(event.request.url.pathSegmentCount)
        let queryCount = String(event.request.url.queryItemCount)
        let hasFragment = String(event.request.url.hasFragment)
        let status = event.response.map { String($0.statusCode) } ?? ""
        let duration = event.durationMilliseconds.map { String(format: "%.2f", $0) } ?? ""
        let errorCategory = event.failure?.category ?? ""
        let diagnosticSummary = event.failure?.diagnosticSummary ?? ""
        let message = event.message ?? ""

        switch event.kind {
        case .failure:
            logger.error("kind=\(event.kind.rawValue, privacy: .public) request_id=\(requestID, privacy: .public) attempt=\(event.attempt, privacy: .public) method=\(method, privacy: .public) scheme=\(scheme, privacy: .public) host=\(host, privacy: .public) port=\(port, privacy: .public) path_segments=\(pathSegments, privacy: .public) query_count=\(queryCount, privacy: .public) fragment=\(hasFragment, privacy: .public) status=\(status, privacy: .public) duration_ms=\(duration, privacy: .public) error=\(errorCategory, privacy: .public) diagnostic=\(diagnosticSummary, privacy: .private) message=\(message, privacy: .private)")
        case .cancellation:
            logger.debug("kind=\(event.kind.rawValue, privacy: .public) request_id=\(requestID, privacy: .public) attempt=\(event.attempt, privacy: .public) method=\(method, privacy: .public) scheme=\(scheme, privacy: .public) host=\(host, privacy: .public) port=\(port, privacy: .public) path_segments=\(pathSegments, privacy: .public) query_count=\(queryCount, privacy: .public) fragment=\(hasFragment, privacy: .public) status=\(status, privacy: .public) duration_ms=\(duration, privacy: .public) error=\(errorCategory, privacy: .public) diagnostic=\(diagnosticSummary, privacy: .private) message=\(message, privacy: .private)")
        case .refreshDiagnostic:
            logger.notice("kind=\(event.kind.rawValue, privacy: .public) request_id=\(requestID, privacy: .public) attempt=\(event.attempt, privacy: .public) method=\(method, privacy: .public) scheme=\(scheme, privacy: .public) host=\(host, privacy: .public) port=\(port, privacy: .public) path_segments=\(pathSegments, privacy: .public) query_count=\(queryCount, privacy: .public) fragment=\(hasFragment, privacy: .public) status=\(status, privacy: .public) duration_ms=\(duration, privacy: .public) error=\(errorCategory, privacy: .public) diagnostic=\(diagnosticSummary, privacy: .private) message=\(message, privacy: .private)")
        case .request, .response:
            logger.info("kind=\(event.kind.rawValue, privacy: .public) request_id=\(requestID, privacy: .public) attempt=\(event.attempt, privacy: .public) method=\(method, privacy: .public) scheme=\(scheme, privacy: .public) host=\(host, privacy: .public) port=\(port, privacy: .public) path_segments=\(pathSegments, privacy: .public) query_count=\(queryCount, privacy: .public) fragment=\(hasFragment, privacy: .public) status=\(status, privacy: .public) duration_ms=\(duration, privacy: .public) error=\(errorCategory, privacy: .public) diagnostic=\(diagnosticSummary, privacy: .private) message=\(message, privacy: .private)")
        }
    }
}
