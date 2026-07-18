import Foundation

protocol CreditsDataSource: Sendable {
    func fetchBalance() async throws -> Int64
    func fetchHistory(last: UUID?, limit: Int) async throws
        -> [CreditsHistoryRecord]
}

struct CreditsDesignMockDataSource: CreditsDataSource {
    static let loadedBalance: Int64 = 8512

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
                reason: CreditsHistoryKind.dailyCheckIn.rawValue,
                createdAt: referenceDate
            )
        ]

        for day in stride(from: 29, through: 3, by: -1) {
            drafts.append(Draft(
                delta: 10,
                reason: CreditsHistoryKind.dailyCheckIn.rawValue,
                createdAt: Self.localDate(
                    calendar: calendar,
                    day: day,
                    hour: 12
                )
            ))
            drafts.append(Draft(
                delta: 100,
                reason: CreditsHistoryKind.friendJoined.rawValue,
                createdAt: Self.localDate(
                    calendar: calendar,
                    day: day,
                    hour: 11
                )
            ))
        }

        var loadedRecords: [CreditsHistoryRecord] = []
        loadedRecords.reserveCapacity(drafts.count)
        var balanceAfter = Self.loadedBalance

        for (index, draft) in drafts.enumerated() {
            if index > 0 {
                balanceAfter -= drafts[index - 1].delta
            }
            loadedRecords.append(CreditsHistoryRecord(
                id: Self.recordID(index + 1),
                delta: draft.delta,
                reason: draft.reason,
                balanceAfter: balanceAfter,
                createdAt: draft.createdAt
            ))
        }
        records = loadedRecords
    }

    func fetchBalance() async throws -> Int64 {
        await Task.yield()
        try Task.checkCancellation()
        return Self.loadedBalance
    }

    func fetchHistory(
        last: UUID?,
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

    private static func recordID(_ ordinal: Int) -> UUID {
        let raw = String(
            format: "00000000-0000-0000-0000-%012X",
            ordinal
        )
        guard let id = UUID(uuidString: raw) else {
            preconditionFailure("Approved Mock UUID must be constructible")
        }
        return id
    }
}
