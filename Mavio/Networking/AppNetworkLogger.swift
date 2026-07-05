import Foundation
import MavioNetwork
import OSLog

struct AppNetworkLogger: MavioNetwork.NetworkLogging {
    private let logger: Logger

    init(
        subsystem: String = Bundle.main.bundleIdentifier ?? "com.mavio.app",
        category: String = "network"
    ) {
        self.logger = Logger(subsystem: subsystem, category: category)
    }

    func log(_ event: NetworkObservationEvent) {
        let sanitized = Self.formattedText(for: event)

        switch event.kind {
        case .failure:
            logger.error("network_event=\(sanitized, privacy: .private)")
        case .cancellation:
            logger.debug("network_event=\(sanitized, privacy: .private)")
        case .refreshDiagnostic:
            logger.notice("network_event=\(sanitized, privacy: .private)")
        case .request, .response:
            logger.info("network_event=\(sanitized, privacy: .private)")
        }
    }

    static func formattedText(for event: NetworkObservationEvent) -> String {
        String(describing: event)
    }
}
