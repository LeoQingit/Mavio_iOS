import Foundation
import MavioNetwork
import XCTest
@testable import Mavio

final class CreditsFeatureModelTests: XCTestCase {
    private var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.locale = Locale(identifier: "en_US_POSIX")
        value.timeZone = TimeZone(secondsFromGMT: 8 * 60 * 60)!
        return value
    }

    func testRealDataSourcePreservesStringIDsAndMapsBothISO8601TimestampForms() async throws {
        let calls = CreditsHistoryCallRecorder()
        let source = MavioCreditsDataSource { last, limit in
            await calls.record(last: last, limit: limit)
            return [
                CreditChangeView(
                    id: "raw-credit-id-1",
                    delta: 10,
                    reason: "daily_check_in",
                    description: "Daily check-in",
                    balanceAfter: 21,
                    createdAt: "2026-07-19T02:03:04.123Z"
                ),
                CreditChangeView(
                    id: "raw-credit-id-2",
                    delta: -2,
                    reason: "adjustment",
                    description: "Manual adjustment",
                    balanceAfter: 19,
                    createdAt: "2026-07-18T02:03:04Z"
                )
            ]
        }

        let records = try await source.fetchHistory(last: "cursor-A", limit: 50)
        let recordedCalls = await calls.values

        XCTAssertEqual(recordedCalls, [.init(last: "cursor-A", limit: 50)])
        XCTAssertEqual(records.map(\.id), ["raw-credit-id-1", "raw-credit-id-2"])
        XCTAssertEqual(records.map(\.delta), [10, -2])
        XCTAssertEqual(
            records.map(\.description),
            ["Daily check-in", "Manual adjustment"]
        )
        XCTAssertEqual(records.map(\.balanceAfter), [21, 19])
        XCTAssertEqual(records[0].createdAt.timeIntervalSince1970, 1_784_426_584.123, accuracy: 0.001)
        XCTAssertEqual(records[1].createdAt.timeIntervalSince1970, 1_784_340_184, accuracy: 0.001)
    }

    func testDesignMockUsesStringCursorAndFiftyItemPages() async throws {
        let source = CreditsDesignMockDataSource(calendar: calendar)
        let first = try await source.fetchHistory(last: nil, limit: 50)
        let second = try await source.fetchHistory(last: first.last?.id, limit: 50)

        XCTAssertEqual(first.count, 50)
        XCTAssertEqual(second.count, 5)
        XCTAssertEqual(first.first?.id, "00000000-0000-0000-0000-000000000001")
        XCTAssertEqual(second.last?.id, "00000000-0000-0000-0000-000000000037")
    }

    func testBenefitCopyAndDeltaFormattingRemainUnchanged() {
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

    @MainActor
    func testFirstPageUsesLimitFiftyPreservesBackendOrderAndKeepsFirstDuplicate() async {
        let duplicateFirst = record(id: "a", delta: 1)
        let duplicateLater = record(id: "a", delta: 999)
        let raw = [duplicateFirst, record(id: "b"), duplicateLater]
        let source = ImmediateCreditsSource([.success(raw)])
        let model = makeModel(source: source)

        model.start()
        await waitUntil { model.initialPhase == .loaded }
        let calls = await source.calls

        XCTAssertEqual(calls, [.init(last: nil, limit: 50)])
        XCTAssertEqual(model.records.map(\.id), ["a", "b"])
        XCTAssertEqual(model.records.first?.delta, 1)
        XCTAssertEqual(model.paginationPhase, .exhausted)
    }

    @MainActor
    func testRawFinalRecordIsCursorAndFewerThanFiftyExhausts() async {
        for count in [0, 49, 50] {
            let page = records(count: count, prefix: "first")
            let source = ImmediateCreditsSource([.success(page)])
            let model = makeModel(source: source)

            model.start()
            await waitUntil { model.initialPhase == .loaded }

            if count < 50 {
                XCTAssertEqual(model.paginationPhase, .exhausted)
            } else {
                XCTAssertEqual(model.paginationPhase, .ready(cursor: "first-49"))
            }
        }
    }

    @MainActor
    func testRefreshPreservesVisibleRowsUntilReplacementSucceeds() async throws {
        let original = records(count: 2, prefix: "old")
        let replacement = records(count: 1, prefix: "new")
        let source = SuspendingCreditsSource(firstPage: original)
        let model = makeModel(source: source)

        model.start()
        await waitUntil { model.initialPhase == .loaded }
        let refresh = Task { await model.refresh() }
        try await source.waitForCallCount(2)

        XCTAssertEqual(model.records.map(\.id), ["old-0", "old-1"])
        XCTAssertEqual(model.initialPhase, .loading)

        await source.resume(replacement)
        await refresh.value
        XCTAssertEqual(model.records.map(\.id), ["new-0"])
        XCTAssertEqual(model.initialPhase, .loaded)
    }

    @MainActor
    func testFirstPageFailurePreservesRowsAndShowsHistoryToast() async throws {
        let original = records(count: 2, prefix: "old")
        let source = SuspendingCreditsSource(firstPage: original)
        var toasts: [(String, MavioToastStyle)] = []
        let model = makeModel(source: source) { toasts.append(($0, $1)) }

        model.start()
        await waitUntil { model.initialPhase == .loaded }
        let refresh = Task { await model.refresh() }
        try await source.waitForCallCount(2)
        await source.fail()
        await refresh.value

        XCTAssertEqual(model.records, original)
        XCTAssertEqual(model.initialPhase, .failed)
        XCTAssertEqual(model.paginationPhase, .unavailable)
        XCTAssertFalse(model.canLoadMore)
        XCTAssertEqual(toasts.map(\.0), ["Unable to load credit history."])
        XCTAssertEqual(toasts.map(\.1), [.warning])
    }

    @MainActor
    func testTrueEmptyFirstPageIsBlankWithoutToast() async {
        let source = ImmediateCreditsSource([.success([])])
        var toasts: [String] = []
        let model = makeModel(source: source) { text, _ in toasts.append(text) }

        model.start()
        await waitUntil { model.initialPhase == .loaded }

        XCTAssertTrue(model.records.isEmpty)
        XCTAssertTrue(model.sections.isEmpty)
        XCTAssertEqual(model.paginationPhase, .exhausted)
        XCTAssertTrue(toasts.isEmpty)
    }

    @MainActor
    func testPaginationDeDuplicatesAcrossPagesAndUsesRawFinalCursor() async {
        let first = records(count: 50, prefix: "first")
        let newRecord = record(id: "new")
        let rawSecond = [newRecord]
            + Array(repeating: first[0], count: 48)
            + [first[10]]
        let source = ImmediateCreditsSource([
            .success(first),
            .success(rawSecond)
        ])
        let model = makeModel(source: source)

        model.start()
        await waitUntil { model.initialPhase == .loaded }
        model.loadMore()
        await waitUntil { model.paginationPhase == .ready(cursor: "first-10") }

        XCTAssertEqual(model.records.map(\.id), first.map(\.id) + ["new"])
        XCTAssertEqual(model.sections.count, 1)
        XCTAssertEqual(model.sections.first?.title, "Today")
        XCTAssertEqual(model.sections.first?.records.map(\.id), first.map(\.id) + ["new"])
        let calls = await source.calls
        XCTAssertEqual(calls[1], .init(last: "first-49", limit: 50))
    }

    @MainActor
    func testFullPageCursorStallSilentlyExhausts() async {
        let first = records(count: 50, prefix: "first")
        let source = ImmediateCreditsSource([
            .success(first),
            .success(Array(repeating: first[49], count: 50))
        ])
        let model = makeModel(source: source)

        model.start()
        await waitUntil { model.initialPhase == .loaded }
        model.loadMore()
        await waitUntil { model.paginationPhase == .exhausted }

        XCTAssertEqual(model.records, first)
    }

    @MainActor
    func testPaginationFailurePreservesCursorDisablesRetryUntilRefresh() async throws {
        let first = records(count: 50, prefix: "first")
        let source = SuspendingCreditsSource(firstPage: first)
        var toasts: [String] = []
        let model = makeModel(source: source) { text, _ in toasts.append(text) }

        model.start()
        await waitUntil { model.initialPhase == .loaded }
        model.loadMore()
        try await source.waitForCallCount(2)
        await source.fail()
        await waitUntil { model.paginationPhase == .failed(cursor: "first-49") }

        XCTAssertEqual(model.records, first)
        XCTAssertFalse(model.isLoadingMore)
        XCTAssertFalse(model.canLoadMore)
        XCTAssertEqual(toasts, ["Unable to load more credit history."])

        model.loadMore()
        for _ in 0..<20 { await Task.yield() }
        let callCount = await source.callCount
        XCTAssertEqual(callCount, 2)

        let refresh = Task { await model.refresh() }
        try await source.waitForCallCount(3)
        await source.resume(first)
        await refresh.value
        XCTAssertTrue(model.canLoadMore)
    }

    @MainActor
    func testCancellationIsSilentAndLateFirstPageCannotPublish() async throws {
        let source = SuspendingCreditsSource()
        var toasts: [String] = []
        let model = makeModel(source: source) { text, _ in toasts.append(text) }

        model.start()
        try await source.waitForCallCount(1)
        model.cancel()
        await source.resume(records(count: 1, prefix: "late"))
        for _ in 0..<20 { await Task.yield() }

        XCTAssertTrue(model.records.isEmpty)
        XCTAssertTrue(toasts.isEmpty)
    }

    @MainActor
    func testCancellationIsSilentAndLatePageCannotPublish() async throws {
        let first = records(count: 50, prefix: "first")
        let source = SuspendingCreditsSource(firstPage: first)
        var toasts: [String] = []
        let model = makeModel(source: source) { text, _ in toasts.append(text) }

        model.start()
        await waitUntil { model.initialPhase == .loaded }
        model.loadMore()
        try await source.waitForCallCount(2)
        model.cancel()
        await source.resume(records(count: 1, prefix: "late"))
        for _ in 0..<20 { await Task.yield() }

        XCTAssertEqual(model.records, first)
        XCTAssertTrue(toasts.isEmpty)
    }

    @MainActor
    private func makeModel(
        source: any CreditsDataSource,
        onToast: @escaping @MainActor @Sendable (String, MavioToastStyle) -> Void = { _, _ in }
    ) -> CreditsFeatureModel {
        CreditsFeatureModel(
            dataSource: source,
            calendar: calendar,
            referenceDate: date(day: 19),
            onToast: onToast
        )
    }

    private func date(day: Int) -> Date {
        calendar.date(from: DateComponents(
            year: 2026,
            month: 7,
            day: day,
            hour: 12
        ))!
    }

    private func record(
        id: String,
        delta: Int64 = 10,
        day: Int = 19
    ) -> CreditsHistoryRecord {
        CreditsHistoryRecord(
            id: id,
            delta: delta,
            reason: "daily_check_in",
            description: "Daily check-in",
            balanceAfter: 0,
            createdAt: date(day: day)
        )
    }

    private func records(count: Int, prefix: String) -> [CreditsHistoryRecord] {
        (0..<count).map { record(id: "\(prefix)-\($0)") }
    }
}

private enum CreditsTestError: Error {
    case expected
    case timedOut
}

private actor CreditsHistoryCallRecorder {
    struct Call: Equatable, Sendable {
        let last: String?
        let limit: Int
    }

    private(set) var values: [Call] = []

    func record(last: String?, limit: Int) {
        values.append(.init(last: last, limit: limit))
    }
}

private actor ImmediateCreditsSource: CreditsDataSource {
    typealias Call = CreditsHistoryCallRecorder.Call

    private var results: [Result<[CreditsHistoryRecord], CreditsTestError>]
    private(set) var calls: [Call] = []

    init(_ results: [Result<[CreditsHistoryRecord], CreditsTestError>]) {
        self.results = results
    }

    func fetchHistory(last: String?, limit: Int) async throws -> [CreditsHistoryRecord] {
        calls.append(.init(last: last, limit: limit))
        guard !results.isEmpty else { return [] }
        return try results.removeFirst().get()
    }
}

private actor SuspendingCreditsSource: CreditsDataSource {
    typealias Call = CreditsHistoryCallRecorder.Call

    private let firstPage: [CreditsHistoryRecord]?
    private(set) var calls: [Call] = []
    private var continuation: CheckedContinuation<[CreditsHistoryRecord], Error>?

    init(firstPage: [CreditsHistoryRecord]? = nil) {
        self.firstPage = firstPage
    }

    func fetchHistory(last: String?, limit: Int) async throws -> [CreditsHistoryRecord] {
        calls.append(.init(last: last, limit: limit))
        if calls.count == 1, let firstPage { return firstPage }
        return try await withCheckedThrowingContinuation { continuation = $0 }
    }

    var callCount: Int { calls.count }

    func waitForCallCount(_ expected: Int) async throws {
        for _ in 0..<1_000 {
            if calls.count >= expected { return }
            await Task.yield()
        }
        throw CreditsTestError.timedOut
    }

    func resume(_ records: [CreditsHistoryRecord]) {
        continuation?.resume(returning: records)
        continuation = nil
    }

    func fail() {
        continuation?.resume(throwing: CreditsTestError.expected)
        continuation = nil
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
