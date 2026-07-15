import Foundation
import XCTest
@testable import Mavio

final class CreditsFeatureModelTests: XCTestCase {
    private var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.locale = Locale(identifier: "en_US_POSIX")
        value.timeZone = TimeZone(secondsFromGMT: 8 * 60 * 60)!
        return value
    }

    func testBenefitCopyAndDeltaFormatting() {
        XCTAssertEqual(
            CreditsBenefit.designValues.map(\.title),
            [
                "AI Coach analysis - coming soon",
                "Social-ready highlight reels - coming soon",
                "Extra cloud storage - coming soon",
                "Redeem for Volosophy swag",
                "Early access to the Volos ball machine"
            ]
        )
        XCTAssertEqual(CreditsDeltaFormatter.string(for: 10), "+10")
        XCTAssertEqual(CreditsDeltaFormatter.string(for: -10), "-10")
        XCTAssertEqual(CreditsDeltaFormatter.string(for: 0), "0")
    }

    func testDesignMockUsesFiftyItemCursorPages() async throws {
        let source = CreditsDesignMockDataSource(calendar: calendar)

        let balance = try await source.fetchBalance()
        XCTAssertEqual(balance, 8512)

        let first = try await source.fetchHistory(last: nil, limit: 50)
        let second = try await source.fetchHistory(last: first.last?.id, limit: 50)
        let exhausted = try await source.fetchHistory(last: second.last?.id, limit: 50)
        let all = first + second

        XCTAssertEqual(first.count, 50)
        XCTAssertEqual(second.count, 5)
        XCTAssertTrue(exhausted.isEmpty)
        XCTAssertEqual(all.count, 55)
        XCTAssertEqual(
            all.first?.id.uuidString,
            "00000000-0000-0000-0000-000000000001"
        )
        XCTAssertEqual(first.last?.reason, CreditsHistoryKind.dailyCheckIn.rawValue)
        XCTAssertEqual(second.first?.reason, CreditsHistoryKind.friendJoined.rawValue)
        XCTAssertEqual(
            calendar.component(.day, from: try XCTUnwrap(first.last?.createdAt)),
            5
        )
        XCTAssertEqual(
            calendar.component(.day, from: try XCTUnwrap(second.first?.createdAt)),
            5
        )
        XCTAssertEqual(
            calendar.dateComponents(
                [.year, .month, .day, .hour],
                from: source.referenceDate
            ),
            DateComponents(year: 2026, month: 6, day: 30, hour: 12)
        )

        XCTAssertEqual(all.first?.balanceAfter, 8512)
        for index in 1..<all.count {
            XCTAssertEqual(
                all[index].balanceAfter,
                all[index - 1].balanceAfter - all[index - 1].delta
            )
        }

        for (index, record) in all.enumerated() {
            let expectedID = UUID(uuidString: String(
                format: "00000000-0000-0000-0000-%012X",
                index + 1
            ))
            XCTAssertEqual(record.id, expectedID)
            XCTAssertEqual(
                calendar.component(.year, from: record.createdAt),
                2026
            )
            XCTAssertEqual(
                calendar.component(.month, from: record.createdAt),
                6
            )

            if index == 0 {
                XCTAssertEqual(record.delta, 10)
                XCTAssertEqual(
                    record.reason,
                    CreditsHistoryKind.dailyCheckIn.rawValue
                )
                XCTAssertEqual(calendar.component(.day, from: record.createdAt), 30)
                XCTAssertEqual(calendar.component(.hour, from: record.createdAt), 12)
            } else {
                let pairIndex = index - 1
                let expectedDay = 29 - pairIndex / 2
                let isDaily = pairIndex.isMultiple(of: 2)
                XCTAssertEqual(record.delta, isDaily ? 10 : 100)
                XCTAssertEqual(
                    record.reason,
                    isDaily
                        ? CreditsHistoryKind.dailyCheckIn.rawValue
                        : CreditsHistoryKind.friendJoined.rawValue
                )
                XCTAssertEqual(
                    calendar.component(.day, from: record.createdAt),
                    expectedDay
                )
                XCTAssertEqual(
                    calendar.component(.hour, from: record.createdAt),
                    isDaily ? 12 : 11
                )
            }
        }
    }

    func testKnownReasonsMapWithoutInventingUnknownReason() {
        XCTAssertEqual(
            CreditsHistoryKind(rawValue: "Daily check-in"),
            .dailyCheckIn
        )
        XCTAssertEqual(
            CreditsHistoryKind(rawValue: "Friend joined with your code"),
            .friendJoined
        )
        XCTAssertNil(CreditsHistoryKind(rawValue: "signup"))
    }

    @MainActor
    func testInitialStateAndDuplicateStartRequestsOnlyOnce() async {
        let mock = CreditsDesignMockDataSource(calendar: calendar)
        let source = CreditsImmediateDataSource(
            balance: .success(8512),
            history: [.success(Array(mock.records.prefix(50)))]
        )
        let model = CreditsFeatureModel(
            dataSource: source,
            calendar: calendar,
            referenceDate: mock.referenceDate
        )

        XCTAssertEqual(model.balance, 0)
        XCTAssertEqual(model.benefits, CreditsBenefit.designValues)
        XCTAssertTrue(model.records.isEmpty)
        XCTAssertTrue(model.sections.isEmpty)
        XCTAssertEqual(model.initialPhase, .idle)

        model.start()
        model.start()
        await waitUntil { model.initialPhase == .loaded }

        XCTAssertEqual(model.balance, 8512)
        XCTAssertEqual(model.records.count, 50)
        XCTAssertEqual(model.sections.first?.title, "Today")
        XCTAssertEqual(model.sections.first?.records.count, 1)
        XCTAssertEqual(model.paginationPhase, .ready(cursor: mock.records[49].id))
        let balanceCallCount = await source.balanceCallCount
        let historyCalls = await source.historyCalls
        XCTAssertEqual(balanceCallCount, 1)
        XCTAssertEqual(historyCalls, [.init(last: nil, limit: 50)])
    }

    @MainActor
    func testInitialFailurePublishesNeitherSide() async {
        let mock = CreditsDesignMockDataSource(calendar: calendar)
        let page = Array(mock.records.prefix(50))
        let sources = [
            CreditsImmediateDataSource(
                balance: .success(999),
                history: [.failure(.expected)]
            ),
            CreditsImmediateDataSource(
                balance: .failure(.expected),
                history: [.success(page)]
            )
        ]

        for source in sources {
            let model = CreditsFeatureModel(
                dataSource: source,
                calendar: calendar,
                referenceDate: mock.referenceDate
            )

            model.start()
            await waitUntil { model.initialPhase == .failed }

            XCTAssertEqual(model.balance, 0)
            XCTAssertTrue(model.records.isEmpty)
            XCTAssertTrue(model.sections.isEmpty)
            XCTAssertEqual(model.paginationPhase, .unavailable)
        }
    }

    @MainActor
    func testInitialPublicationWaitsForBothResults() async throws {
        let mock = CreditsDesignMockDataSource(calendar: calendar)

        for balanceFinishesFirst in [true, false] {
            let source = CreditsInitialSuspendingDataSource()
            let model = CreditsFeatureModel(
                dataSource: source,
                calendar: calendar,
                referenceDate: mock.referenceDate
            )

            model.start()
            try await source.waitForBothRequests()
            if balanceFinishesFirst {
                await source.resumeBalance(8512)
            } else {
                await source.resumeHistory(Array(mock.records.prefix(50)))
            }
            for _ in 0..<20 { await Task.yield() }

            XCTAssertEqual(model.balance, 0)
            XCTAssertTrue(model.records.isEmpty)
            XCTAssertEqual(model.initialPhase, .loading)

            if balanceFinishesFirst {
                await source.resumeHistory(Array(mock.records.prefix(50)))
            } else {
                await source.resumeBalance(8512)
            }
            await waitUntil { model.initialPhase == .loaded }

            XCTAssertEqual(model.balance, 8512)
            XCTAssertEqual(model.records.count, 50)
        }
    }

    @MainActor
    func testInitialPageCountsUseZeroThroughFortyNineAsExhausted() async {
        let mock = CreditsDesignMockDataSource(calendar: calendar)

        for count in [0, 49, 50] {
            let page = Array(mock.records.prefix(count))
            let source = CreditsImmediateDataSource(
                balance: .success(8512),
                history: [.success(page)]
            )
            let model = CreditsFeatureModel(
                dataSource: source,
                calendar: calendar,
                referenceDate: mock.referenceDate
            )

            model.start()
            await waitUntil { model.initialPhase == .loaded }

            XCTAssertEqual(model.records.count, count)
            if count < CreditsFeatureModel.pageSize {
                XCTAssertEqual(model.paginationPhase, .exhausted)
            } else {
                XCTAssertEqual(
                    model.paginationPhase,
                    .ready(cursor: mock.records[49].id)
                )
            }
            let historyCalls = await source.historyCalls
            XCTAssertEqual(historyCalls, [.init(last: nil, limit: 50)])
        }
    }

    @MainActor
    func testInitialCancellationRejectsLateAtomicCompletion() async throws {
        let mock = CreditsDesignMockDataSource(calendar: calendar)
        let source = CreditsInitialSuspendingDataSource()
        let model = CreditsFeatureModel(
            dataSource: source,
            calendar: calendar,
            referenceDate: mock.referenceDate
        )

        model.start()
        try await source.waitForBothRequests()
        model.cancel()
        await source.resumeBalance(8512)
        await source.resumeHistory(Array(mock.records.prefix(50)))
        for _ in 0..<20 { await Task.yield() }

        XCTAssertEqual(model.balance, 0)
        XCTAssertTrue(model.records.isEmpty)
        XCTAssertTrue(model.sections.isEmpty)
        XCTAssertEqual(model.initialPhase, .failed)
        XCTAssertEqual(model.paginationPhase, .unavailable)
    }

    @MainActor
    func testCancelBeforeStartPermanentlyRejectsInitialIntent() async {
        let source = CreditsImmediateDataSource(
            balance: .success(8512),
            history: [.success([])]
        )
        let model = CreditsFeatureModel(dataSource: source)

        model.cancel()
        model.start()
        for _ in 0..<20 { await Task.yield() }

        let balanceCallCount = await source.balanceCallCount
        let historyCalls = await source.historyCalls
        XCTAssertEqual(balanceCallCount, 0)
        XCTAssertTrue(historyCalls.isEmpty)
        XCTAssertEqual(model.initialPhase, .idle)
    }

    @MainActor
    func testSecondPageMergesJunFiveAndExhausts() async {
        let source = CreditsDesignMockDataSource(calendar: calendar)
        let model = CreditsFeatureModel(
            dataSource: source,
            calendar: calendar,
            referenceDate: source.referenceDate
        )

        model.start()
        await waitUntil { model.initialPhase == .loaded }
        XCTAssertEqual(model.records.count, 50)

        model.loadMore()
        model.loadMore()
        await waitUntil { model.paginationPhase == .exhausted }

        XCTAssertEqual(model.records.count, 55)
        XCTAssertEqual(
            model.sections.first(where: { $0.title == "Jun 5" })?.records.count,
            2
        )
        XCTAssertEqual(model.balance, 8512)
    }

    @MainActor
    func testPageFailureRetainsRowsAndRetriesSameCursor() async {
        let mock = CreditsDesignMockDataSource(calendar: calendar)
        let first = Array(mock.records.prefix(50))
        let second = Array(mock.records.dropFirst(50))
        let cursor = try! XCTUnwrap(first.last?.id)
        let source = CreditsImmediateDataSource(
            balance: .success(8512),
            history: [
                .success(first),
                .failure(.expected),
                .success(second)
            ]
        )
        let model = CreditsFeatureModel(
            dataSource: source,
            calendar: calendar,
            referenceDate: mock.referenceDate
        )

        model.start()
        await waitUntil { model.initialPhase == .loaded }
        model.loadMore()
        await waitUntil { model.paginationPhase == .failed(cursor: cursor) }

        XCTAssertEqual(model.records.count, 50)

        model.loadMore()
        await waitUntil { model.paginationPhase == .exhausted }

        XCTAssertEqual(model.records.count, 55)
        let historyCalls = await source.historyCalls
        XCTAssertEqual(historyCalls, [
            .init(last: nil, limit: 50),
            .init(last: cursor, limit: 50),
            .init(last: cursor, limit: 50)
        ])
    }

    @MainActor
    func testPageDeDuplicationKeepsFirstSeenOrder() async {
        let mock = CreditsDesignMockDataSource(calendar: calendar)
        let first = Array(mock.records.prefix(50))
        let duplicate = first[10]
        let uniqueTail = Array(mock.records.dropFirst(50))
        let source = CreditsImmediateDataSource(
            balance: .success(8512),
            history: [
                .success(first),
                .success([duplicate] + uniqueTail)
            ]
        )
        let model = CreditsFeatureModel(
            dataSource: source,
            calendar: calendar,
            referenceDate: mock.referenceDate
        )

        model.start()
        await waitUntil { model.initialPhase == .loaded }
        model.loadMore()
        await waitUntil { model.paginationPhase == .exhausted }

        XCTAssertEqual(model.records.count, 55)
        XCTAssertEqual(model.records.map(\.id), mock.records.map(\.id))
        XCTAssertEqual(Set(model.records.map(\.id)).count, 55)
    }

    @MainActor
    func testFullPageWithUnchangedCursorSilentlyExhausts() async {
        let mock = CreditsDesignMockDataSource(calendar: calendar)
        let first = Array(mock.records.prefix(50))
        let cursorRecord = first[49]
        let source = CreditsImmediateDataSource(
            balance: .success(8512),
            history: [
                .success(first),
                .success(Array(repeating: cursorRecord, count: 50))
            ]
        )
        let model = CreditsFeatureModel(
            dataSource: source,
            calendar: calendar,
            referenceDate: mock.referenceDate
        )

        model.start()
        await waitUntil { model.initialPhase == .loaded }
        model.loadMore()
        await waitUntil { model.paginationPhase == .exhausted }

        XCTAssertEqual(model.records.count, 50)
    }

    @MainActor
    func testLaterPageCountsUseZeroThroughFortyNineAsExhausted() async {
        let mock = CreditsDesignMockDataSource(calendar: calendar)
        let first = Array(mock.records.prefix(50))

        for count in [0, 49, 50] {
            let page = makeCreditsTestPage(
                count: count,
                before: mock.records.last!.createdAt
            )
            var history: [
                Result<[CreditsHistoryRecord], CreditsTestError>
            ] = [.success(first), .success(page)]
            if count == 50 {
                history.append(.success([]))
            }
            let source = CreditsImmediateDataSource(
                balance: .success(8512),
                history: history
            )
            let model = CreditsFeatureModel(
                dataSource: source,
                calendar: calendar,
                referenceDate: mock.referenceDate
            )

            model.start()
            await waitUntil { model.initialPhase == .loaded }
            model.loadMore()

            if count < CreditsFeatureModel.pageSize {
                await waitUntil { model.paginationPhase == .exhausted }
            } else {
                let cursor = page[49].id
                await waitUntil {
                    model.paginationPhase == .ready(cursor: cursor)
                }
                model.loadMore()
                await waitUntil { model.paginationPhase == .exhausted }
                let calls = await source.historyCalls
                XCTAssertEqual(calls.last, .init(last: cursor, limit: 50))
            }

            XCTAssertEqual(model.records.count, 50 + count)
            XCTAssertEqual(model.balance, 8512)
        }
    }

    @MainActor
    func testRawDuplicateFinalIDBecomesNextCursor() async {
        let mock = CreditsDesignMockDataSource(calendar: calendar)
        let first = Array(mock.records.prefix(50))
        let requestedCursor = first[49].id
        let rawNextCursor = first[10].id
        let rawPage =
            Array(repeating: first[0], count: 49) + [first[10]]
        let source = CreditsImmediateDataSource(
            balance: .success(8512),
            history: [
                .success(first),
                .success(rawPage),
                .success([])
            ]
        )
        let model = CreditsFeatureModel(
            dataSource: source,
            calendar: calendar,
            referenceDate: mock.referenceDate
        )

        model.start()
        await waitUntil { model.initialPhase == .loaded }
        model.loadMore()
        await waitUntil {
            model.paginationPhase == .ready(cursor: rawNextCursor)
        }

        XCTAssertEqual(model.records.count, 50)
        model.loadMore()
        await waitUntil { model.paginationPhase == .exhausted }

        let calls = await source.historyCalls
        XCTAssertEqual(calls, [
            .init(last: nil, limit: 50),
            .init(last: requestedCursor, limit: 50),
            .init(last: rawNextCursor, limit: 50)
        ])
    }

    @MainActor
    func testCancellationRejectsLatePageCompletion() async throws {
        let mock = CreditsDesignMockDataSource(calendar: calendar)
        let first = Array(mock.records.prefix(50))
        let second = Array(mock.records.dropFirst(50))
        let source = CreditsSuspendingDataSource(
            balance: 8512,
            firstPage: first
        )
        let model = CreditsFeatureModel(
            dataSource: source,
            calendar: calendar,
            referenceDate: mock.referenceDate
        )

        model.start()
        await waitUntil { model.initialPhase == .loaded }
        model.loadMore()
        try await source.waitForSecondHistoryCall()
        model.loadMore()
        for _ in 0..<20 { await Task.yield() }
        let historyCallCount = await source.recordedHistoryCallCount
        XCTAssertEqual(historyCallCount, 2)

        model.cancel()
        await source.resumeSecondPage(second)
        for _ in 0..<20 { await Task.yield() }

        XCTAssertEqual(model.records.count, 50)
        XCTAssertEqual(model.paginationPhase, .failed(cursor: first[49].id))

        model.loadMore()
        for _ in 0..<20 { await Task.yield() }
        let finalHistoryCallCount = await source.recordedHistoryCallCount
        XCTAssertEqual(finalHistoryCallCount, 2)
    }
}

private enum CreditsTestError: Error {
    case expected
    case timedOut
}

private actor CreditsImmediateDataSource: CreditsDataSource {
    struct HistoryCall: Equatable, Sendable {
        let last: UUID?
        let limit: Int
    }

    private let balanceResult: Result<Int64, CreditsTestError>
    private var historyResults:
        [Result<[CreditsHistoryRecord], CreditsTestError>]

    private(set) var balanceCallCount = 0
    private(set) var historyCalls: [HistoryCall] = []

    init(
        balance: Result<Int64, CreditsTestError>,
        history: [Result<[CreditsHistoryRecord], CreditsTestError>]
    ) {
        balanceResult = balance
        historyResults = history
    }

    func fetchBalance() async throws -> Int64 {
        balanceCallCount += 1
        return try balanceResult.get()
    }

    func fetchHistory(
        last: UUID?,
        limit: Int
    ) async throws -> [CreditsHistoryRecord] {
        historyCalls.append(.init(last: last, limit: limit))
        guard !historyResults.isEmpty else { return [] }
        return try historyResults.removeFirst().get()
    }
}

private actor CreditsSuspendingDataSource: CreditsDataSource {
    private let balance: Int64
    private let firstPage: [CreditsHistoryRecord]
    private var historyCallCount = 0
    private var secondPageContinuation:
        CheckedContinuation<[CreditsHistoryRecord], Error>?

    init(balance: Int64, firstPage: [CreditsHistoryRecord]) {
        self.balance = balance
        self.firstPage = firstPage
    }

    func fetchBalance() async throws -> Int64 {
        balance
    }

    func fetchHistory(
        last: UUID?,
        limit: Int
    ) async throws -> [CreditsHistoryRecord] {
        historyCallCount += 1
        if historyCallCount == 1 {
            return firstPage
        }
        return try await withCheckedThrowingContinuation {
            secondPageContinuation = $0
        }
    }

    func waitForSecondHistoryCall() async throws {
        for _ in 0..<1_000 {
            if historyCallCount >= 2 { return }
            await Task.yield()
        }
        throw CreditsTestError.timedOut
    }

    var recordedHistoryCallCount: Int {
        historyCallCount
    }

    func resumeSecondPage(_ page: [CreditsHistoryRecord]) {
        secondPageContinuation?.resume(returning: page)
        secondPageContinuation = nil
    }
}

private func makeCreditsTestPage(
    count: Int,
    before referenceDate: Date
) -> [CreditsHistoryRecord] {
    (0..<count).map { index in
        CreditsHistoryRecord(
            id: UUID(),
            delta: 10,
            reason: CreditsHistoryKind.dailyCheckIn.rawValue,
            balanceAfter: 0,
            createdAt: referenceDate.addingTimeInterval(
                -Double(index + 1) * 60
            )
        )
    }
}

private actor CreditsInitialSuspendingDataSource: CreditsDataSource {
    private var balanceRequested = false
    private var historyRequested = false
    private var balanceContinuation: CheckedContinuation<Int64, Error>?
    private var historyContinuation:
        CheckedContinuation<[CreditsHistoryRecord], Error>?

    func fetchBalance() async throws -> Int64 {
        balanceRequested = true
        return try await withCheckedThrowingContinuation {
            balanceContinuation = $0
        }
    }

    func fetchHistory(
        last: UUID?,
        limit: Int
    ) async throws -> [CreditsHistoryRecord] {
        historyRequested = true
        return try await withCheckedThrowingContinuation {
            historyContinuation = $0
        }
    }

    func waitForBothRequests() async throws {
        for _ in 0..<1_000 {
            if balanceRequested && historyRequested { return }
            await Task.yield()
        }
        throw CreditsTestError.timedOut
    }

    func resumeBalance(_ balance: Int64) {
        balanceContinuation?.resume(returning: balance)
        balanceContinuation = nil
    }

    func resumeHistory(_ page: [CreditsHistoryRecord]) {
        historyContinuation?.resume(returning: page)
        historyContinuation = nil
    }
}

@MainActor
private func waitUntil(
    _ predicate: @escaping @MainActor () -> Bool,
    file: StaticString = #filePath,
    line: UInt = #line
) async {
    for _ in 0..<1_000 {
        if predicate() { return }
        await Task.yield()
    }
    XCTFail("Timed out waiting for Credits state", file: file, line: line)
}
