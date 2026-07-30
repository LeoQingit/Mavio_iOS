import Foundation
import MavioNetwork

protocol CreditsDataSource: Sendable {
    func fetchHistory(last: String?, limit: Int) async throws
        -> [CreditsHistoryRecord]
}

struct MavioCreditsDataSource: CreditsDataSource {
    typealias Loader = @Sendable (String?, Int) async throws
        -> [CreditChangeView]

    private let load: Loader

    init(load: @escaping Loader = { last, limit in
        try await MavioAPIClient.send(MavioUserAPI.listCredits(
            last: last,
            limit: limit
        ))
    }) {
        self.load = load
    }

    func fetchHistory(
        last: String?,
        limit: Int
    ) async throws -> [CreditsHistoryRecord] {
        try await load(last, limit).map { view in
            guard let date = Self.parse(view.createdAt) else {
                throw MappingError.invalidCreatedAt
            }
            return CreditsHistoryRecord(
                id: view.id,
                delta: view.delta,
                reason: view.reason,
                description: view.description,
                balanceAfter: view.balanceAfter,
                createdAt: date
            )
        }
    }

    private enum MappingError: Error {
        case invalidCreatedAt
    }

    private static func parse(_ value: String) -> Date? {
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [
            .withInternetDateTime,
            .withFractionalSeconds
        ]
        return fractional.date(from: value)
            ?? ISO8601DateFormatter().date(from: value)
    }
}

struct CreditsDesignMockDataSource: CreditsDataSource {
    let referenceDate: Date
    let records: [CreditsHistoryRecord]

    init(calendar: Calendar = .autoupdatingCurrent) {
        referenceDate = Self.localDate(
            calendar: calendar,
            day: 30,
            hour: 12
        )

        var drafts = [
            Draft(
                delta: 10,
                reason: "daily_check_in",
                description: "Daily check-in",
                createdAt: referenceDate
            )
        ]

        for day in stride(from: 29, through: 3, by: -1) {
            drafts.append(Draft(
                delta: 10,
                reason: "daily_check_in",
                description: "Daily check-in",
                createdAt: Self.localDate(
                    calendar: calendar,
                    day: day,
                    hour: 12
                )
            ))
            drafts.append(Draft(
                delta: 100,
                reason: "invite_rewarded",
                description: "Friend joined with your code",
                createdAt: Self.localDate(
                    calendar: calendar,
                    day: day,
                    hour: 11
                )
            ))
        }

        var loadedRecords: [CreditsHistoryRecord] = []
        loadedRecords.reserveCapacity(drafts.count)
        var balanceAfter: Int64 = 8512

        for (index, draft) in drafts.enumerated() {
            if index > 0 {
                balanceAfter -= drafts[index - 1].delta
            }
            loadedRecords.append(CreditsHistoryRecord(
                id: Self.recordID(index + 1),
                delta: draft.delta,
                reason: draft.reason,
                description: draft.description,
                balanceAfter: balanceAfter,
                createdAt: draft.createdAt
            ))
        }
        records = loadedRecords
    }

    func fetchHistory(
        last: String?,
        limit: Int
    ) async throws -> [CreditsHistoryRecord] {
        await Task.yield()
        try Task.checkCancellation()
        guard limit > 0 else { return [] }

        let startIndex: Int
        if let last {
            guard let cursorIndex = records.firstIndex(where: { $0.id == last }) else {
                return []
            }
            startIndex = records.index(after: cursorIndex)
        } else {
            startIndex = records.startIndex
        }

        return Array(records.dropFirst(startIndex).prefix(limit))
    }

    private struct Draft {
        let delta: Int64
        let reason: String
        let description: String
        let createdAt: Date
    }

    private static func localDate(
        calendar: Calendar,
        day: Int,
        hour: Int
    ) -> Date {
        guard let date = calendar.date(from: DateComponents(
            calendar: calendar,
            timeZone: calendar.timeZone,
            year: 2026,
            month: 6,
            day: day,
            hour: hour
        )) else {
            preconditionFailure("Approved Mock date must be constructible")
        }
        return date
    }

    private static func recordID(_ ordinal: Int) -> String {
        String(
            format: "00000000-0000-0000-0000-%012X",
            ordinal
        )
    }
}
