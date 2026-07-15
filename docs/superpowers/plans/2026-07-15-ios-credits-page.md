# iOS Credits Page Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (\`- [ ]\`) syntax for tracking.

**Goal:** Build the approved visual-only Credits page, deterministic cursor-paged Mock Feature Model, reusable bottom-pagination ScrollView, and Home/Profile navigation without touching the real network layer.

**Architecture:** CreditsView renders read-only model state and composes an app-local PaginatedScrollView. CreditsFeatureModel owns initial and cursor-pagination state behind a two-method CreditsDataSource seam; CreditsDesignMockDataSource supplies 55 stable API-shaped records in two pages. Home and Profile create fresh Mock-backed destinations in their existing NavigationStacks.

**Tech Stack:** Swift 6 compiler in Swift 5 language mode, SwiftUI,
Observation, Foundation, XCTest, UIKit hosting tests, Xcode asset catalogs,
iOS 17.

## Global Constraints

- Work only in /Users/leoqin/Developer/Mavio/mavio_ios/.worktrees/credits-page on branch codex/credits-page.
- Preserve the approved design in docs/superpowers/specs/2026-07-15-ios-credits-page-design.md.
- Use Mock data only. Do not import or modify MavioNetwork, its package source, or its gitlink.
- Do not add BxRefreshableScrollView or any other dependency.
- Fixed cursor page size is 50; first request uses last=nil; later requests use the raw final record ID.
- Initial UI is balance 0, five visible benefits, History title, and no history rows.
- The only loading chrome is the approved 30pt later-page footer with a 20pt system spinner.
- Do not add pull-to-refresh, cache, retry button, error copy, end-of-list copy, analytics, haptics, row actions, Dynamic Type work, or VoiceOver-specific work.
- Home remains 82 and Profile remains 8512.
- Preserve standard NavigationStack push/pop and system edge-swipe back.
- Replace only the six Credits-dedicated assets and add two new Credits-only assets; do not alter shared Profile, Sign-up, gift, sparkle, or navigation assets.
- Do not edit project.pbxproj: the project uses filesystem-synchronized source and test groups.
- Use apply_patch for text-file edits. Preserve every unrelated user change.
- Follow red-green-refactor: every source change starts from a focused failing test.
- Commit after every task with only that task's files.
- The user owns final visual acceptance.

---

## File Map

### New production files

- Mavio/Features/Credits/CreditsModels.swift
  - Immutable benefits, API-shaped history records, date sections, known reason kinds, and delta formatting.
- Mavio/Features/Credits/CreditsDataSource.swift
  - Two-method async data seam and deterministic 55-record Mock implementation.
- Mavio/Features/Credits/CreditsFeatureModel.swift
  - @MainActor @Observable initial and cursor-pagination state machine.
- Mavio/Design/PaginatedScrollView.swift
  - Generic content-end geometry latch and approved loading footer.
- Mavio/Features/Credits/CreditsView.swift
  - Fixed navigation, summary, benefit card, History sections, and lifecycle wiring.

### New test files

- MavioTests/CreditsFeatureModelTests.swift
  - Value-model, Mock, atomic initial-load, pagination, de-duplication, grouping, failure, and cancellation tests.
- MavioTests/CreditsPaginationTests.swift
  - Pure viewport-latch and pagination footer metric tests.
- MavioTests/CreditsViewTests.swift
  - Credits copy, metrics, assets, and hosting tests.

### Existing files to modify

- Mavio/Design/MavioUI.swift
  - Add two Credits-only asset-name constants.
- Mavio/Features/Analysis/HomeAnalysisFlow.swift
  - Add the Home Credits route and push intent.
- Mavio/App/HomeView.swift
  - Connect the existing Credits group and add the exact 22pt hit geometry.
- Mavio/App/MainTabView.swift
  - Add Profile path/destination, Credits destinations, selected-path tab-bar rule, and exact Profile hit geometry.
- MavioTests/MavioUITests.swift
  - Extend existing route, tab-bar, entry metric, and hosting checks.

### Asset catalog changes

- Replace PNGs in:
  - Mavio/Assets.xcassets/icon_credit_unlock_ai_coach.imageset
  - Mavio/Assets.xcassets/icon_credit_unlock_highlight_reels.imageset
  - Mavio/Assets.xcassets/icon_credit_unlock_cloud_storage.imageset
  - Mavio/Assets.xcassets/icon_credit_unlock_swag_box.imageset
  - Mavio/Assets.xcassets/icon_credit_unlock_volos_machine.imageset
  - Mavio/Assets.xcassets/icon_credit_history_check_in.imageset
- Create:
  - Mavio/Assets.xcassets/icon_credit_balance_sparkles.imageset
  - Mavio/Assets.xcassets/icon_credit_history_friend_joined.imageset

---

### Task 1: Credits value types and deterministic cursor Mock

**Files:**

- Create: Mavio/Features/Credits/CreditsModels.swift
- Create: Mavio/Features/Credits/CreditsDataSource.swift
- Create: MavioTests/CreditsFeatureModelTests.swift

**Interfaces:**

- Produces:
  - CreditsBenefit.designValues: [CreditsBenefit]
  - CreditsHistoryRecord(id:delta:reason:balanceAfter:createdAt:)
  - CreditsHistorySection(day:title:records:)
  - CreditsHistoryKind(rawValue:)
  - CreditsDeltaFormatter.string(for:)
  - CreditsDataSource.fetchBalance()
  - CreditsDataSource.fetchHistory(last:limit:)
  - CreditsDesignMockDataSource.referenceDate
- Consumes: Foundation only.

- [ ] **Step 1: Write failing value-model and Mock contract tests**

Add this initial test file:

~~~swift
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

        XCTAssertEqual(try await source.fetchBalance(), 8512)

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
}
~~~

- [ ] **Step 2: Run the focused test and verify the red state**

Run:

~~~bash
xcodebuild test \
  -project Mavio.xcodeproj \
  -scheme Mavio \
  -destination 'platform=iOS Simulator,id=76E33707-B778-4B7D-8364-A16CBD9C030F' \
  -only-testing:MavioTests/CreditsFeatureModelTests \
  CODE_SIGNING_ALLOWED=NO
~~~

Expected: compilation fails because CreditsBenefit, CreditsDeltaFormatter,
CreditsHistoryKind, and CreditsDesignMockDataSource do not exist.

- [ ] **Step 3: Add the immutable Credits value types**

Create Mavio/Features/Credits/CreditsModels.swift:

~~~swift
import Foundation

enum CreditsBenefitKind: String, CaseIterable, Sendable {
    case aiCoach
    case highlightReels
    case cloudStorage
    case swag
    case ballMachine
}

struct CreditsBenefit: Identifiable, Equatable, Sendable {
    let kind: CreditsBenefitKind
    let title: String

    var id: CreditsBenefitKind { kind }

    static let designValues = [
        CreditsBenefit(kind: .aiCoach, title: "AI Coach analysis - coming soon"),
        CreditsBenefit(
            kind: .highlightReels,
            title: "Social-ready highlight reels - coming soon"
        ),
        CreditsBenefit(
            kind: .cloudStorage,
            title: "Extra cloud storage - coming soon"
        ),
        CreditsBenefit(kind: .swag, title: "Redeem for Volosophy swag"),
        CreditsBenefit(
            kind: .ballMachine,
            title: "Early access to the Volos ball machine"
        )
    ]
}

enum CreditsHistoryKind: String, Sendable {
    case dailyCheckIn = "Daily check-in"
    case friendJoined = "Friend joined with your code"
}

struct CreditsHistoryRecord: Identifiable, Equatable, Sendable {
    let id: UUID
    let delta: Int64
    let reason: String
    let balanceAfter: Int64
    let createdAt: Date

    var kind: CreditsHistoryKind? {
        CreditsHistoryKind(rawValue: reason)
    }

    var deltaText: String {
        CreditsDeltaFormatter.string(for: delta)
    }
}

struct CreditsHistorySection: Identifiable, Equatable, Sendable {
    let day: Date
    let title: String
    let records: [CreditsHistoryRecord]

    var id: Date { day }
}

enum CreditsDeltaFormatter {
    static func string(for delta: Int64) -> String {
        delta > 0 ? "+\(delta)" : String(delta)
    }
}
~~~

- [ ] **Step 4: Add the two-method data seam and 55-record Mock**

Create Mavio/Features/Credits/CreditsDataSource.swift:

~~~swift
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
~~~

- [ ] **Step 5: Run the focused test and verify green**

Run the Task 1 xcodebuild command again.

Expected: CreditsFeatureModelTests passes with 3 tests and the Mock page split
is 50 then 5.

- [ ] **Step 6: Commit the domain and Mock seam**

~~~bash
git add \
  Mavio/Features/Credits/CreditsModels.swift \
  Mavio/Features/Credits/CreditsDataSource.swift \
  MavioTests/CreditsFeatureModelTests.swift
git commit -m "feat: add credits mock data"
~~~

---

### Task 2: Atomic initial Credits Feature Model

**Files:**

- Create: Mavio/Features/Credits/CreditsFeatureModel.swift
- Modify: MavioTests/CreditsFeatureModelTests.swift

**Interfaces:**

- Consumes:
  - CreditsDataSource.fetchBalance()
  - CreditsDataSource.fetchHistory(last:limit:)
  - CreditsBenefit.designValues
- Produces:
  - CreditsFeatureModel.start()
  - CreditsFeatureModel.cancel()
  - read-only balance, benefits, records, sections, initialPhase, and
    paginationPhase
  - canLoadMore and isLoadingMore

- [ ] **Step 1: Add failing initial-state, atomic-success, and failure tests**

Append these tests inside CreditsFeatureModelTests:

~~~swift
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
~~~

Add these helpers after the test class:

~~~swift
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
~~~

- [ ] **Step 2: Run the focused test and verify the red state**

Run the Task 1 xcodebuild command.

Expected: compilation fails because CreditsFeatureModel and its phases do not
exist.

- [ ] **Step 3: Implement the observable initial state machine**

Create Mavio/Features/Credits/CreditsFeatureModel.swift:

~~~swift
import Foundation
import Observation

@MainActor
@Observable
final class CreditsFeatureModel {
    enum InitialPhase: Equatable {
        case idle
        case loading
        case loaded
        case failed
    }

    enum PaginationPhase: Equatable {
        case unavailable
        case ready(cursor: UUID)
        case loading(cursor: UUID)
        case failed(cursor: UUID)
        case exhausted
    }

    static let pageSize = 50

    private(set) var balance: Int64 = 0
    private(set) var records: [CreditsHistoryRecord] = []
    private(set) var sections: [CreditsHistorySection] = []
    private(set) var initialPhase: InitialPhase = .idle
    private(set) var paginationPhase: PaginationPhase = .unavailable

    let benefits = CreditsBenefit.designValues

    @ObservationIgnored private let dataSource: any CreditsDataSource
    @ObservationIgnored private let calendar: Calendar
    @ObservationIgnored private let locale: Locale
    @ObservationIgnored private let referenceDate: Date
    @ObservationIgnored private var seenIDs: Set<UUID> = []
    @ObservationIgnored private var initialTask: Task<Void, Never>?
    @ObservationIgnored private var initialRequestID: UUID?
    @ObservationIgnored private var isTerminated = false

    init(
        dataSource: any CreditsDataSource,
        calendar: Calendar = .autoupdatingCurrent,
        locale: Locale = Locale(identifier: "en_US_POSIX"),
        referenceDate: Date = .now
    ) {
        self.dataSource = dataSource
        self.calendar = calendar
        self.locale = locale
        self.referenceDate = referenceDate
    }

    deinit {
        initialTask?.cancel()
    }

    var canLoadMore: Bool {
        switch paginationPhase {
        case .ready, .failed:
            true
        case .unavailable, .loading, .exhausted:
            false
        }
    }

    var isLoadingMore: Bool {
        if case .loading = paginationPhase { return true }
        return false
    }

    func start() {
        guard !isTerminated, initialPhase == .idle else { return }

        initialPhase = .loading
        let requestID = UUID()
        initialRequestID = requestID
        let dataSource = dataSource

        initialTask = Task { @MainActor [weak self] in
            do {
                async let loadedBalance = dataSource.fetchBalance()
                async let loadedPage = dataSource.fetchHistory(
                    last: nil,
                    limit: Self.pageSize
                )
                let result = try await (loadedBalance, loadedPage)
                self?.applyInitial(
                    balance: result.0,
                    rawPage: result.1,
                    requestID: requestID
                )
            } catch is CancellationError {
                self?.finishInitialCancellation(requestID: requestID)
            } catch {
                self?.finishInitialFailure(requestID: requestID)
            }
        }
    }

    func cancel() {
        isTerminated = true
        initialRequestID = nil
        initialTask?.cancel()
        initialTask = nil
        if initialPhase == .loading {
            initialPhase = .failed
        }
    }

    private func applyInitial(
        balance: Int64,
        rawPage: [CreditsHistoryRecord],
        requestID: UUID
    ) {
        guard
            initialRequestID == requestID,
            !Task.isCancelled
        else {
            return
        }

        let uniquePage = Self.unique(rawPage, excluding: [])
        self.balance = balance
        records = uniquePage
        seenIDs = Set(uniquePage.map(\.id))
        sections = makeSections(from: uniquePage)
        initialPhase = .loaded

        if rawPage.count < Self.pageSize {
            paginationPhase = .exhausted
        } else if let cursor = rawPage.last?.id {
            paginationPhase = .ready(cursor: cursor)
        } else {
            paginationPhase = .exhausted
        }

        initialRequestID = nil
        initialTask = nil
    }

    private func finishInitialFailure(requestID: UUID) {
        guard initialRequestID == requestID else { return }
        initialPhase = .failed
        paginationPhase = .unavailable
        initialRequestID = nil
        initialTask = nil
    }

    private func finishInitialCancellation(requestID: UUID) {
        guard initialRequestID == requestID else { return }
        initialPhase = .failed
        initialRequestID = nil
        initialTask = nil
    }

    private func makeSections(
        from records: [CreditsHistoryRecord]
    ) -> [CreditsHistorySection] {
        var grouped: [(day: Date, records: [CreditsHistoryRecord])] = []

        for record in records {
            let day = calendar.startOfDay(for: record.createdAt)
            if grouped.last?.day == day {
                grouped[grouped.count - 1].records.append(record)
            } else {
                grouped.append((day: day, records: [record]))
            }
        }

        return grouped.map {
            CreditsHistorySection(
                day: $0.day,
                title: title(for: $0.day),
                records: $0.records
            )
        }
    }

    private func title(for day: Date) -> String {
        if calendar.isDate(day, inSameDayAs: referenceDate) {
            return "Today"
        }

        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.locale = locale
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "MMM d"
        return formatter.string(from: day)
    }

    private static func unique(
        _ records: [CreditsHistoryRecord],
        excluding existingIDs: Set<UUID>
    ) -> [CreditsHistoryRecord] {
        var seen = existingIDs
        return records.filter { seen.insert($0.id).inserted }
    }
}
~~~

- [ ] **Step 4: Run the focused test and verify green**

Run the Task 1 xcodebuild command.

Expected: CreditsFeatureModelTests passes with 9 tests; neither side publishes
while the other remains suspended, either-side failure is atomic, 0/49/50
completion is correct, and cancellation permanently rejects stale or new
load intents.

- [ ] **Step 5: Commit the initial state machine**

~~~bash
git add \
  Mavio/Features/Credits/CreditsFeatureModel.swift \
  MavioTests/CreditsFeatureModelTests.swift
git commit -m "feat: load initial credits snapshot"
~~~

---

### Task 3: Cursor pagination, de-duplication, retry, and cancellation

**Files:**

- Modify: Mavio/Features/Credits/CreditsFeatureModel.swift
- Modify: MavioTests/CreditsFeatureModelTests.swift

**Interfaces:**

- Consumes the Task 2 phases and the Task 1 cursor data seam.
- Produces:
  - CreditsFeatureModel.loadMore()
  - one page task per current cursor
  - ready, failed, and exhausted transitions
  - silent ID de-duplication and full section recomputation

- [ ] **Step 1: Add failing second-page, retry, de-duplication, and cursor tests**

Append these tests inside CreditsFeatureModelTests:

~~~swift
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
~~~

- [ ] **Step 2: Add the failing late-completion cancellation test**

Append this test inside CreditsFeatureModelTests:

~~~swift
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
~~~

Add this helper after CreditsImmediateDataSource:

~~~swift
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
~~~

- [ ] **Step 3: Run the focused test and verify the red state**

Run the Task 1 xcodebuild command.

Expected: compilation fails because CreditsFeatureModel has no loadMore()
method and no page-task state.

- [ ] **Step 4: Add page-task ownership and cancellation**

In CreditsFeatureModel, add these observation-ignored properties:

~~~swift
    @ObservationIgnored private var pageTask: Task<Void, Never>?
    @ObservationIgnored private var pageRequestID: UUID?
~~~

Replace deinit and cancel() with:

~~~swift
    deinit {
        initialTask?.cancel()
        pageTask?.cancel()
    }

    func cancel() {
        isTerminated = true
        initialRequestID = nil
        initialTask?.cancel()
        initialTask = nil
        if initialPhase == .loading {
            initialPhase = .failed
        }

        if case .loading(let cursor) = paginationPhase {
            paginationPhase = .failed(cursor: cursor)
        }
        pageRequestID = nil
        pageTask?.cancel()
        pageTask = nil
    }
~~~

- [ ] **Step 5: Implement later-page state transitions**

Add these methods to CreditsFeatureModel:

~~~swift
    func loadMore() {
        guard !isTerminated else { return }

        let cursor: UUID
        switch paginationPhase {
        case .ready(let readyCursor), .failed(let readyCursor):
            cursor = readyCursor
        case .unavailable, .loading, .exhausted:
            return
        }

        let requestID = UUID()
        pageRequestID = requestID
        paginationPhase = .loading(cursor: cursor)
        let dataSource = dataSource

        pageTask = Task { @MainActor [weak self] in
            do {
                let page = try await dataSource.fetchHistory(
                    last: cursor,
                    limit: Self.pageSize
                )
                self?.applyPage(
                    rawPage: page,
                    requestedCursor: cursor,
                    requestID: requestID
                )
            } catch is CancellationError {
                self?.finishPageCancellation(
                    cursor: cursor,
                    requestID: requestID
                )
            } catch {
                self?.finishPageFailure(
                    cursor: cursor,
                    requestID: requestID
                )
            }
        }
    }

    private func applyPage(
        rawPage: [CreditsHistoryRecord],
        requestedCursor: UUID,
        requestID: UUID
    ) {
        guard
            pageRequestID == requestID,
            !Task.isCancelled
        else {
            return
        }

        let uniquePage = Self.unique(rawPage, excluding: seenIDs)
        records.append(contentsOf: uniquePage)
        seenIDs.formUnion(uniquePage.map(\.id))
        sections = makeSections(from: records)

        if rawPage.count < Self.pageSize {
            paginationPhase = .exhausted
        } else if
            let nextCursor = rawPage.last?.id,
            nextCursor != requestedCursor
        {
            paginationPhase = .ready(cursor: nextCursor)
        } else {
            paginationPhase = .exhausted
        }

        pageRequestID = nil
        pageTask = nil
    }

    private func finishPageFailure(
        cursor: UUID,
        requestID: UUID
    ) {
        guard pageRequestID == requestID else { return }
        paginationPhase = .failed(cursor: cursor)
        pageRequestID = nil
        pageTask = nil
    }

    private func finishPageCancellation(
        cursor: UUID,
        requestID: UUID
    ) {
        finishPageFailure(cursor: cursor, requestID: requestID)
    }
~~~

- [ ] **Step 6: Run the focused test and verify green**

Run the Task 1 xcodebuild command.

Expected: all CreditsFeatureModelTests pass, including 0/49/50 later-page
completion, the exact-50 empty probe, one in-flight request, raw-final cursor
advancement, the 55-record merge, same-cursor retry, duplicate suppression,
no-progress exhaustion, and late-completion cancellation.

- [ ] **Step 7: Commit the cursor state machine**

~~~bash
git add \
  Mavio/Features/Credits/CreditsFeatureModel.swift \
  MavioTests/CreditsFeatureModelTests.swift
git commit -m "feat: paginate credits history"
~~~

---

### Task 4: Reusable bottom-paginated ScrollView

**Files:**

- Create: Mavio/Design/PaginatedScrollView.swift
- Create: MavioTests/CreditsPaginationTests.swift

**Interfaces:**

- Consumes:
  - canLoadMore: Bool
  - isLoadingMore: Bool
  - onLoadMore: () -> Void
  - caller-provided SwiftUI content
- Produces:
  - PaginationViewportLatch.update(markerMinY:viewportHeight:canLoadMore:isLoadingMore:)
  - PaginationFooter
  - PaginatedScrollView<Content>
  - Metrics.footerHeight=30, spinnerSize=20, verticalPadding=5

- [ ] **Step 1: Write failing viewport-latch and footer metric tests**

Create MavioTests/CreditsPaginationTests.swift:

~~~swift
import Foundation
import SwiftUI
import UIKit
import XCTest
@testable import Mavio

final class CreditsPaginationTests: XCTestCase {
    func testViewportLatchEmitsOnlyWhenEnteringFromBelow() {
        var latch = PaginationViewportLatch()

        XCTAssertFalse(latch.update(
            markerMinY: 101,
            viewportHeight: 100,
            canLoadMore: true,
            isLoadingMore: false
        ))
        XCTAssertTrue(latch.update(
            markerMinY: 100,
            viewportHeight: 100,
            canLoadMore: true,
            isLoadingMore: false
        ))
        XCTAssertFalse(latch.update(
            markerMinY: 50,
            viewportHeight: 100,
            canLoadMore: true,
            isLoadingMore: false
        ))
        XCTAssertFalse(latch.update(
            markerMinY: -1,
            viewportHeight: 100,
            canLoadMore: true,
            isLoadingMore: false
        ))
        XCTAssertFalse(latch.update(
            markerMinY: 0,
            viewportHeight: 100,
            canLoadMore: true,
            isLoadingMore: false
        ))
    }

    func testViewportLatchHonorsAvailabilityAndLoadingGates() {
        var unavailableLatch = PaginationViewportLatch()
        XCTAssertFalse(unavailableLatch.update(
            markerMinY: 101,
            viewportHeight: 100,
            canLoadMore: false,
            isLoadingMore: false
        ))
        XCTAssertFalse(unavailableLatch.update(
            markerMinY: 100,
            viewportHeight: 100,
            canLoadMore: false,
            isLoadingMore: false
        ))

        var loadingLatch = PaginationViewportLatch()
        XCTAssertFalse(loadingLatch.update(
            markerMinY: 101,
            viewportHeight: 100,
            canLoadMore: true,
            isLoadingMore: true
        ))
        XCTAssertFalse(loadingLatch.update(
            markerMinY: 100,
            viewportHeight: 100,
            canLoadMore: true,
            isLoadingMore: true
        ))
    }

    func testFailureRequiresLeaveBeforeRetryEntry() {
        var latch = PaginationViewportLatch()

        XCTAssertFalse(latch.update(
            markerMinY: 101,
            viewportHeight: 100,
            canLoadMore: true,
            isLoadingMore: false
        ))
        XCTAssertTrue(latch.update(
            markerMinY: 100,
            viewportHeight: 100,
            canLoadMore: true,
            isLoadingMore: false
        ))
        XCTAssertFalse(latch.update(
            markerMinY: 50,
            viewportHeight: 100,
            canLoadMore: true,
            isLoadingMore: false
        ))
        XCTAssertFalse(latch.update(
            markerMinY: 101,
            viewportHeight: 100,
            canLoadMore: true,
            isLoadingMore: false
        ))
        XCTAssertTrue(latch.update(
            markerMinY: 100,
            viewportHeight: 100,
            canLoadMore: true,
            isLoadingMore: false
        ))
    }

    func testPaginationFooterMetricsMatchApprovedComponent() {
        XCTAssertEqual(PaginatedScrollViewMetrics.footerHeight, 30)
        XCTAssertEqual(PaginatedScrollViewMetrics.spinnerSize, 20)
        XCTAssertEqual(PaginatedScrollViewMetrics.verticalPadding, 5)
        XCTAssertEqual(PaginatedScrollViewMetrics.idleFooterHeight, 0)
        XCTAssertEqual(
            PaginatedScrollViewMetrics.height(isLoading: true),
            30
        )
        XCTAssertEqual(
            PaginatedScrollViewMetrics.height(isLoading: false),
            0
        )
    }

    @MainActor
    func testPaginationFooterRendersApprovedHeights() {
        let loading = UIHostingController(
            rootView: PaginationFooter(isLoading: true)
        )
        let idle = UIHostingController(
            rootView: PaginationFooter(isLoading: false)
        )

        XCTAssertEqual(
            loading.sizeThatFits(
                in: CGSize(width: 375, height: 1_000)
            ).height,
            30,
            accuracy: 0.5
        )
        XCTAssertEqual(
            idle.sizeThatFits(
                in: CGSize(width: 375, height: 1_000)
            ).height,
            0,
            accuracy: 0.5
        )
    }

    @MainActor
    func testPaginatedScrollViewHostsWithoutARefreshSurface() {
        let view = PaginatedScrollView(
            canLoadMore: true,
            isLoadingMore: false,
            onLoadMore: {}
        ) {
            Color.clear.frame(height: 1_000)
        }

        XCTAssertNotNil(UIHostingController(rootView: view).view)
    }

    func testSourceWiresGeometryCallbackAndExcludesRefresh() throws {
        let repositoryRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let sourceURL = repositoryRoot.appendingPathComponent(
            "Mavio/Design/PaginatedScrollView.swift"
        )
        let source = try String(contentsOf: sourceURL, encoding: .utf8)

        XCTAssertTrue(source.contains(
            ".onPreferenceChange(PaginationMarkerPreferenceKey.self)"
        ))
        XCTAssertTrue(source.contains("onLoadMore()"))
        XCTAssertTrue(source.contains(
            "PaginationFooter(isLoading: isLoadingMore)"
        ))
        XCTAssertTrue(source.contains(".progressViewStyle(.circular)"))
        XCTAssertTrue(source.contains(".controlSize(.regular)"))
        XCTAssertTrue(source.contains(
            ".tint(MavioUI.Colors.textSecondary)"
        ))
        XCTAssertFalse(source.contains(".refreshable"))
    }
}
~~~

- [ ] **Step 2: Run the focused test and verify the red state**

Run:

~~~bash
xcodebuild test \
  -project Mavio.xcodeproj \
  -scheme Mavio \
  -destination 'platform=iOS Simulator,id=76E33707-B778-4B7D-8364-A16CBD9C030F' \
  -only-testing:MavioTests/CreditsPaginationTests \
  CODE_SIGNING_ALLOWED=NO
~~~

Expected: compilation fails because PaginationViewportLatch,
PaginatedScrollViewMetrics, and PaginatedScrollView do not exist.

- [ ] **Step 3: Implement the pure entry latch and geometry preference**

Create Mavio/Design/PaginatedScrollView.swift with:

~~~swift
import SwiftUI

enum PaginatedScrollViewMetrics {
    static let footerHeight: CGFloat = 30
    static let spinnerSize: CGFloat = 20
    static let verticalPadding: CGFloat = 5
    static let idleFooterHeight: CGFloat = 0

    static func height(isLoading: Bool) -> CGFloat {
        isLoading ? footerHeight : idleFooterHeight
    }
}

struct PaginationViewportLatch: Equatable {
    enum Region: Equatable {
        case above
        case inside
        case below
    }

    private(set) var previousRegion: Region?

    mutating func update(
        markerMinY: CGFloat,
        viewportHeight: CGFloat,
        canLoadMore: Bool,
        isLoadingMore: Bool
    ) -> Bool {
        let currentRegion = Self.region(
            markerMinY: markerMinY,
            viewportHeight: viewportHeight
        )
        let enteredFromBelow =
            previousRegion == .below && currentRegion == .inside
        previousRegion = currentRegion
        return enteredFromBelow && canLoadMore && !isLoadingMore
    }

    private static func region(
        markerMinY: CGFloat,
        viewportHeight: CGFloat
    ) -> Region {
        if markerMinY < 0 { return .above }
        if markerMinY > viewportHeight { return .below }
        return .inside
    }
}

private struct PaginationMarkerPreferenceKey: PreferenceKey {
    static let defaultValue: CGFloat = .infinity

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

struct PaginationFooter: View {
    let isLoading: Bool

    var body: some View {
        Group {
            if isLoading {
                ProgressView()
                    .progressViewStyle(.circular)
                    .controlSize(.regular)
                    .tint(MavioUI.Colors.textSecondary)
                    .frame(
                        width: PaginatedScrollViewMetrics.spinnerSize,
                        height: PaginatedScrollViewMetrics.spinnerSize
                    )
                    .frame(maxWidth: .infinity)
                    .padding(
                        .vertical,
                        PaginatedScrollViewMetrics.verticalPadding
                    )
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: PaginatedScrollViewMetrics.height(
            isLoading: isLoading
        ))
    }
}
~~~

- [ ] **Step 4: Implement the generic ScrollView and approved footer**

Append to Mavio/Design/PaginatedScrollView.swift:

~~~swift
struct PaginatedScrollView<Content: View>: View {
    private static var coordinateSpaceName: String {
        "PaginatedScrollViewViewport"
    }

    let canLoadMore: Bool
    let isLoadingMore: Bool
    let onLoadMore: () -> Void
    private let content: () -> Content

    @State private var latch = PaginationViewportLatch()

    init(
        canLoadMore: Bool,
        isLoadingMore: Bool,
        onLoadMore: @escaping () -> Void,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.canLoadMore = canLoadMore
        self.isLoadingMore = isLoadingMore
        self.onLoadMore = onLoadMore
        self.content = content
    }

    var body: some View {
        GeometryReader { viewport in
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 0) {
                    content()

                    GeometryReader { marker in
                        Color.clear.preference(
                            key: PaginationMarkerPreferenceKey.self,
                            value: marker.frame(
                                in: .named(Self.coordinateSpaceName)
                            ).minY
                        )
                    }
                    .frame(height: 0)

                    PaginationFooter(isLoading: isLoadingMore)
                }
            }
            .coordinateSpace(name: Self.coordinateSpaceName)
            .onPreferenceChange(PaginationMarkerPreferenceKey.self) { minY in
                if latch.update(
                    markerMinY: minY,
                    viewportHeight: viewport.size.height,
                    canLoadMore: canLoadMore,
                    isLoadingMore: isLoadingMore
                ) {
                    onLoadMore()
                }
            }
        }
    }
}
~~~

- [ ] **Step 5: Run the focused test and verify green**

Run the Task 4 xcodebuild command.

Expected: CreditsPaginationTests passes with 7 tests. The latch rejects entry
from above, emits only for below-to-inside crossings, the actual footer sizes
to 30pt/0pt, the geometry preference invokes onLoadMore(), and the source has
no refresh modifier or top-refresh action.

- [ ] **Step 6: Commit the pagination component**

~~~bash
git add \
  Mavio/Design/PaginatedScrollView.swift \
  MavioTests/CreditsPaginationTests.swift
git commit -m "feat: add paginated scroll view"
~~~

---

### Task 5: Exact Credits-only Lanhu assets

**Files:**

- Modify: Mavio/Design/MavioUI.swift
- Create: MavioTests/CreditsViewTests.swift
- Replace: the six approved Credits-dedicated imageset PNG triplets
- Create: icon_credit_balance_sparkles.imageset with 1x/2x/3x PNGs and
  Contents.json
- Create: icon_credit_history_friend_joined.imageset with 1x/2x/3x PNGs and
  Contents.json

**Interfaces:**

- Produces:
  - MavioUI.Assets.creditBalanceSparkles
  - MavioUI.Assets.creditHistoryFriendJoined
  - eight exact 16pt Credits asset families
- Consumes: the approved Lanhu slice IDs and iOS 1x/2x/3x URLs.

- [ ] **Step 1: Write failing asset-name, bundle, and logical-size tests**

Create MavioTests/CreditsViewTests.swift:

~~~swift
import SwiftUI
import UIKit
import XCTest
@testable import Mavio

final class CreditsViewTests: XCTestCase {
    private let assetNames = [
        MavioUI.Assets.creditBalanceSparkles,
        MavioUI.Assets.iconCreditUnlockAICoach,
        MavioUI.Assets.iconCreditUnlockHighlightReels,
        MavioUI.Assets.iconCreditUnlockCloudStorage,
        MavioUI.Assets.iconCreditUnlockSwagBox,
        MavioUI.Assets.iconCreditUnlockVolosMachine,
        MavioUI.Assets.iconCreditHistoryCheckIn,
        MavioUI.Assets.creditHistoryFriendJoined
    ]

    func testCreditsAssetNamesAreFeatureSpecific() {
        XCTAssertEqual(
            MavioUI.Assets.creditBalanceSparkles,
            "icon_credit_balance_sparkles"
        )
        XCTAssertEqual(
            MavioUI.Assets.creditHistoryFriendJoined,
            "icon_credit_history_friend_joined"
        )
        XCTAssertEqual(
            MavioUI.Assets.iconCreditHistoryCheckIn,
            "icon_credit_history_check_in"
        )
        XCTAssertNotEqual(
            MavioUI.Assets.creditBalanceSparkles,
            MavioUI.Assets.iconCreditsSparkles
        )
        XCTAssertNotEqual(
            MavioUI.Assets.creditHistoryFriendJoined,
            MavioUI.Assets.iconGiftMuted
        )
    }

    func testCreditsAssetsAreBundledAtSixteenPointLogicalSize() throws {
        for assetName in assetNames {
            let image = try XCTUnwrap(
                UIImage(named: assetName),
                "\(assetName) should be bundled"
            )
            XCTAssertEqual(image.size, CGSize(width: 16, height: 16))
        }
    }
}
~~~

- [ ] **Step 2: Run the focused test and verify the red state**

Run:

~~~bash
xcodebuild test \
  -project Mavio.xcodeproj \
  -scheme Mavio \
  -destination 'platform=iOS Simulator,id=76E33707-B778-4B7D-8364-A16CBD9C030F' \
  -only-testing:MavioTests/CreditsViewTests \
  CODE_SIGNING_ALLOWED=NO
~~~

Expected: compilation fails because creditBalanceSparkles and
creditHistoryFriendJoined do not exist.

- [ ] **Step 3: Add only the two feature-specific asset constants**

Insert creditBalanceSparkles immediately after the existing shared
iconCreditsSparkles declaration:

~~~swift
        static let creditBalanceSparkles = "icon_credit_balance_sparkles"
~~~

Insert creditHistoryFriendJoined immediately after the existing
iconCreditHistoryCheckIn declaration:

~~~swift
        static let creditHistoryFriendJoined = "icon_credit_history_friend_joined"
~~~

Do not redeclare or edit the six existing iconCreditUnlock* and
iconCreditHistoryCheckIn constants. Keep iconCreditsSparkles and
iconGiftMuted unchanged for their current shared consumers.

- [ ] **Step 4: Download the approved iOS scale triplets**

The user has already approved the complete iOS 1x/2x/3x set. From the
credits-page worktree, run this shell function and the eight exact calls:

~~~bash
download_credit_asset() {
  base_url="$1"
  asset_name="$2"
  asset_dir="Mavio/Assets.xcassets/$asset_name.imageset"
  mkdir -p "$asset_dir"
  curl -fsSL "$base_url?x-oss-process=image/resize,w_16,h_16/format,png" \
    -o "$asset_dir/$asset_name.png"
  curl -fsSL "$base_url?x-oss-process=image/resize,w_32,h_32/format,png" \
    -o "$asset_dir/$asset_name@2x.png"
  curl -fsSL "$base_url?x-oss-process=image/resize,w_48,h_48/format,png" \
    -o "$asset_dir/$asset_name@3x.png"
}

download_credit_asset \
  'https://lanhu-oss-2537-2.lanhuapp.com/FigmaSlicePNG99e92335a1cee73e1bfbe01467f8e100.png' \
  'icon_credit_balance_sparkles'
download_credit_asset \
  'https://lanhu-oss-2537-2.lanhuapp.com/FigmaSlicePNGfc69286f4e111e4964a61deac1e72bab.png' \
  'icon_credit_unlock_ai_coach'
download_credit_asset \
  'https://lanhu-oss-2537-2.lanhuapp.com/FigmaSlicePNGf7b50110e6cbc981489ad5ebf5a759c1.png' \
  'icon_credit_unlock_highlight_reels'
download_credit_asset \
  'https://lanhu-oss-2537-2.lanhuapp.com/FigmaSlicePNG0c4ee02ea4922374331122543d21b3b1.png' \
  'icon_credit_unlock_cloud_storage'
download_credit_asset \
  'https://lanhu-oss-2537-2.lanhuapp.com/FigmaSlicePNGb0c6793ae6f8fcd3dac7cc99d9a43ff7.png' \
  'icon_credit_unlock_swag_box'
download_credit_asset \
  'https://lanhu-oss-2537-2.lanhuapp.com/FigmaSlicePNG275410d6da20ea259bd2888cdaa54bfb.png' \
  'icon_credit_unlock_volos_machine'
download_credit_asset \
  'https://lanhu-oss-2537-2.lanhuapp.com/FigmaSlicePNGb5710b67a2b5d1b4894ffe8883b3c57e.png' \
  'icon_credit_history_check_in'
download_credit_asset \
  'https://lanhu-oss-2537-2.lanhuapp.com/FigmaSlicePNG041c1c3ddadc91d176ed8fc4ebe7ab37.png' \
  'icon_credit_history_friend_joined'
~~~

Do not download or replace the Lanhu back slice; icon_nav_back remains the
existing global asset.

- [ ] **Step 5: Add Contents.json for both new imagesets**

Create
Mavio/Assets.xcassets/icon_credit_balance_sparkles.imageset/Contents.json:

~~~json
{
  "images" : [
    {
      "filename" : "icon_credit_balance_sparkles.png",
      "idiom" : "universal",
      "scale" : "1x"
    },
    {
      "filename" : "icon_credit_balance_sparkles@2x.png",
      "idiom" : "universal",
      "scale" : "2x"
    },
    {
      "filename" : "icon_credit_balance_sparkles@3x.png",
      "idiom" : "universal",
      "scale" : "3x"
    }
  ],
  "info" : {
    "author" : "xcode",
    "version" : 1
  }
}
~~~

Create
Mavio/Assets.xcassets/icon_credit_history_friend_joined.imageset/Contents.json:

~~~json
{
  "images" : [
    {
      "filename" : "icon_credit_history_friend_joined.png",
      "idiom" : "universal",
      "scale" : "1x"
    },
    {
      "filename" : "icon_credit_history_friend_joined@2x.png",
      "idiom" : "universal",
      "scale" : "2x"
    },
    {
      "filename" : "icon_credit_history_friend_joined@3x.png",
      "idiom" : "universal",
      "scale" : "3x"
    }
  ],
  "info" : {
    "author" : "xcode",
    "version" : 1
  }
}
~~~

- [ ] **Step 6: Verify every binary dimension before running tests**

Run:

~~~bash
sips -g pixelWidth -g pixelHeight \
  Mavio/Assets.xcassets/icon_credit_*.imageset/*.png
~~~

Expected: each approved family reports 16x16, 32x32, and 48x48 pixels for its
1x, 2x, and 3x filenames. No file reports 14px or 64px.

- [ ] **Step 7: Run the focused asset test and verify green**

Run the Task 5 xcodebuild command.

Expected: CreditsViewTests passes with 2 tests and all eight images resolve at
16pt logical size.

- [ ] **Step 8: Commit the isolated resource update**

~~~bash
git add \
  Mavio/Design/MavioUI.swift \
  Mavio/Assets.xcassets/icon_credit_*.imageset \
  MavioTests/CreditsViewTests.swift
git commit -m "feat: add exact credits assets"
~~~

---

### Task 6: Pixel-specified Credits page

**Files:**

- Create: Mavio/Features/Credits/CreditsView.swift
- Modify: MavioTests/CreditsViewTests.swift

**Interfaces:**

- Consumes:
  - CreditsFeatureModel read-only state and intents
  - PaginatedScrollView
  - Task 5 asset constants
  - existing MavioUI colors and typography
- Produces:
  - CreditsView()
  - CreditsView(model:)
  - CreditsView.Metrics
  - CreditsView.Copy

- [ ] **Step 1: Add failing copy and metric tests**

Append these tests inside CreditsViewTests:

~~~swift
    func testCreditsCopyMatchesApprovedDesign() {
        XCTAssertEqual(CreditsView.Copy.navigationTitle, "Credits")
        XCTAssertEqual(CreditsView.Copy.summaryTitle, "Your Credits")
        XCTAssertEqual(
            CreditsView.Copy.descriptionLine1,
            "Earn credits by checking in daily and inviting friends."
        )
        XCTAssertEqual(
            CreditsView.Copy.descriptionLine2,
            "Spend them on premium features as they roll out."
        )
        XCTAssertEqual(CreditsView.Copy.cardTitle, "What credits unlock")
        XCTAssertEqual(CreditsView.Copy.historyTitle, "History")
    }

    func testCreditsMetricsMatchApprovedDesign() {
        XCTAssertEqual(CreditsView.Metrics.navigationHeight, 54)
        XCTAssertEqual(CreditsView.Metrics.navigationDividerHeight, 1)
        XCTAssertEqual(
            CreditsView.Metrics.navigationColor,
            .init(
                red: 18.0 / 255.0,
                green: 18.0 / 255.0,
                blue: 24.0 / 255.0,
                opacity: 0.90
            )
        )
        XCTAssertEqual(
            CreditsView.Metrics.dividerColor,
            .init(red: 1, green: 1, blue: 1, opacity: 0.05)
        )
        XCTAssertEqual(
            CreditsView.Metrics.navigationFont,
            .init(role: .interRegular, size: 20)
        )
        XCTAssertEqual(CreditsView.Metrics.backHitSize, 44)
        XCTAssertEqual(CreditsView.Metrics.backIconSize, 20)
        XCTAssertEqual(CreditsView.Metrics.backVisualLeading, 24)
        XCTAssertEqual(CreditsView.Metrics.horizontalInset, 24)
        XCTAssertEqual(CreditsView.Metrics.letterSpacing, 0)
        XCTAssertEqual(CreditsView.Metrics.summaryTop, 16)
        XCTAssertEqual(CreditsView.Metrics.summaryTitleHeight, 15)
        XCTAssertEqual(
            CreditsView.Metrics.summaryFont,
            .init(role: .interMedium, size: 12)
        )
        XCTAssertEqual(CreditsView.Metrics.balanceTop, 12)
        XCTAssertEqual(CreditsView.Metrics.balanceRowHeight, 40)
        XCTAssertEqual(CreditsView.Metrics.balanceIconSize, 16)
        XCTAssertEqual(CreditsView.Metrics.balanceSpacing, 6)
        XCTAssertEqual(
            CreditsView.Metrics.balanceFont,
            .init(role: .sansationBold, size: 36)
        )
        XCTAssertEqual(CreditsView.Metrics.descriptionTop, 12)
        XCTAssertEqual(CreditsView.Metrics.descriptionLineHeight, 16)
        XCTAssertEqual(
            CreditsView.Metrics.descriptionFont,
            .init(role: .interRegular, size: 12)
        )
        XCTAssertEqual(CreditsView.Metrics.cardTop, 16)
        XCTAssertEqual(CreditsView.Metrics.cardHeight, 208)
        XCTAssertEqual(CreditsView.Metrics.cardOuterRadius, 12)
        XCTAssertEqual(CreditsView.Metrics.cardInnerRadius, 11)
        XCTAssertEqual(CreditsView.Metrics.cardBorderWidth, 1)
        XCTAssertEqual(
            CreditsView.Metrics.cardGradientStartColor,
            .init(red: 1, green: 1, blue: 1, opacity: 0.05)
        )
        XCTAssertEqual(
            CreditsView.Metrics.cardGradientEndColor,
            .init(red: 1, green: 1, blue: 1, opacity: 0)
        )
        XCTAssertEqual(CreditsView.Metrics.cardGradientStartLocation, 0)
        XCTAssertEqual(CreditsView.Metrics.cardGradientEndLocation, 1)
        XCTAssertEqual(CreditsView.Metrics.cardGradientStartX, 0.5)
        XCTAssertEqual(CreditsView.Metrics.cardGradientStartY, 0)
        XCTAssertEqual(CreditsView.Metrics.cardGradientEndX, 1)
        XCTAssertEqual(CreditsView.Metrics.cardGradientEndY, 1)
        XCTAssertEqual(
            CreditsView.Metrics.cardFillColor,
            .init(red: 0.07, green: 0.07, blue: 0.09, opacity: 0.90)
        )
        XCTAssertEqual(CreditsView.Metrics.cardTitleTop, 12)
        XCTAssertEqual(CreditsView.Metrics.cardHorizontalInset, 16)
        XCTAssertEqual(CreditsView.Metrics.cardTitleHeight, 20)
        XCTAssertEqual(
            CreditsView.Metrics.cardTitleFont,
            .init(role: .interSemibold, size: 14)
        )
        XCTAssertEqual(CreditsView.Metrics.firstBenefitTop, 16)
        XCTAssertEqual(CreditsView.Metrics.benefitRowHeight, 16)
        XCTAssertEqual(CreditsView.Metrics.benefitRowSpacing, 16)
        XCTAssertEqual(CreditsView.Metrics.benefitIconSize, 16)
        XCTAssertEqual(CreditsView.Metrics.benefitIconTextSpacing, 8)
        XCTAssertEqual(
            CreditsView.Metrics.benefitFont,
            .init(role: .interRegular, size: 13)
        )
        XCTAssertEqual(CreditsView.Metrics.historyTop, 16)
        XCTAssertEqual(CreditsView.Metrics.historyTitleHeight, 20)
        XCTAssertEqual(
            CreditsView.Metrics.historyTitleFont,
            .init(role: .interSemibold, size: 16)
        )
        XCTAssertEqual(CreditsView.Metrics.firstDateTop, 16)
        XCTAssertEqual(CreditsView.Metrics.dateHeight, 20)
        XCTAssertEqual(
            CreditsView.Metrics.dateFont,
            .init(role: .interMedium, size: 12)
        )
        XCTAssertEqual(CreditsView.Metrics.rowTop, 12)
        XCTAssertEqual(CreditsView.Metrics.rowHeight, 20)
        XCTAssertEqual(CreditsView.Metrics.nextDateTop, 24)
        XCTAssertEqual(CreditsView.Metrics.historyIconSize, 16)
        XCTAssertEqual(CreditsView.Metrics.historyIconTextSpacing, 8)
        XCTAssertEqual(
            CreditsView.Metrics.historyLabelFont,
            .init(role: .interRegular, size: 14)
        )
        XCTAssertEqual(
            CreditsView.Metrics.historyDeltaFont,
            .init(role: .sansationBold, size: 14)
        )
    }
~~~

- [ ] **Step 2: Add failing initial and loaded hosting tests**

Append:

~~~swift
    @MainActor
    func testInitialAndLoadedCreditsViewsHost() async {
        let calendar = Calendar.autoupdatingCurrent
        let source = CreditsDesignMockDataSource(calendar: calendar)
        let initialModel = CreditsFeatureModel(
            dataSource: source,
            calendar: calendar,
            referenceDate: source.referenceDate
        )
        XCTAssertNotNil(UIHostingController(
            rootView: NavigationStack {
                CreditsView(model: initialModel)
            }
        ).view)

        let loadedModel = CreditsFeatureModel(
            dataSource: source,
            calendar: calendar,
            referenceDate: source.referenceDate
        )
        loadedModel.start()
        for _ in 0..<1_000 {
            if loadedModel.initialPhase == .loaded { break }
            await Task.yield()
        }
        XCTAssertEqual(loadedModel.initialPhase, .loaded)
        XCTAssertNotNil(UIHostingController(
            rootView: NavigationStack {
                CreditsView(model: loadedModel)
            }
        ).view)
    }
~~~

- [ ] **Step 3: Run the focused test and verify the red state**

Run the Task 5 xcodebuild command.

Expected: compilation fails because CreditsView does not exist.

- [ ] **Step 4: Create the page shell, lifecycle, and exact constants**

Create Mavio/Features/Credits/CreditsView.swift with:

~~~swift
import SwiftUI

struct CreditsView: View {
    struct FontSpec: Equatable {
        enum Role: Equatable {
            case interRegular
            case interMedium
            case interSemibold
            case sansationBold
        }

        let role: Role
        let size: CGFloat

        var font: Font {
            switch role {
            case .interRegular:
                MavioUI.Typography.inter(size)
            case .interMedium:
                MavioUI.Typography.inter(size, weight: .medium)
            case .interSemibold:
                MavioUI.Typography.inter(size, weight: .semibold)
            case .sansationBold:
                MavioUI.Typography.sansation(size, weight: .bold)
            }
        }
    }

    struct RGBA: Equatable {
        let red: Double
        let green: Double
        let blue: Double
        let opacity: Double

        var color: Color {
            Color(
                red: red,
                green: green,
                blue: blue,
                opacity: opacity
            )
        }
    }

    enum Metrics {
        static let navigationHeight: CGFloat = 54
        static let navigationDividerHeight: CGFloat = 1
        static let navigationColor = RGBA(
            red: 18.0 / 255.0,
            green: 18.0 / 255.0,
            blue: 24.0 / 255.0,
            opacity: 0.90
        )
        static let dividerColor = RGBA(
            red: 1,
            green: 1,
            blue: 1,
            opacity: 0.05
        )
        static let navigationFont = FontSpec(
            role: .interRegular,
            size: 20
        )
        static let backHitSize: CGFloat = 44
        static let backIconSize: CGFloat = 20
        static let backVisualLeading: CGFloat = 24
        static let horizontalInset: CGFloat = 24
        static let letterSpacing: CGFloat = 0

        static let summaryTop: CGFloat = 16
        static let summaryTitleHeight: CGFloat = 15
        static let summaryFont = FontSpec(role: .interMedium, size: 12)
        static let balanceTop: CGFloat = 12
        static let balanceRowHeight: CGFloat = 40
        static let balanceIconSize: CGFloat = 16
        static let balanceSpacing: CGFloat = 6
        static let balanceFont = FontSpec(role: .sansationBold, size: 36)
        static let descriptionTop: CGFloat = 12
        static let descriptionLineHeight: CGFloat = 16
        static let descriptionFont = FontSpec(
            role: .interRegular,
            size: 12
        )

        static let cardTop: CGFloat = 16
        static let cardHeight: CGFloat = 208
        static let cardOuterRadius: CGFloat = 12
        static let cardInnerRadius: CGFloat = 11
        static let cardBorderWidth: CGFloat = 1
        static let cardGradientStartColor = RGBA(
            red: 1,
            green: 1,
            blue: 1,
            opacity: 0.05
        )
        static let cardGradientEndColor = RGBA(
            red: 1,
            green: 1,
            blue: 1,
            opacity: 0
        )
        static let cardGradientStartLocation: CGFloat = 0
        static let cardGradientEndLocation: CGFloat = 1
        static let cardGradientStartX: CGFloat = 0.5
        static let cardGradientStartY: CGFloat = 0
        static let cardGradientEndX: CGFloat = 1
        static let cardGradientEndY: CGFloat = 1
        static let cardFillColor = RGBA(
            red: 0.07,
            green: 0.07,
            blue: 0.09,
            opacity: 0.90
        )
        static let cardTitleTop: CGFloat = 12
        static let cardHorizontalInset: CGFloat = 16
        static let cardTitleHeight: CGFloat = 20
        static let cardTitleFont = FontSpec(
            role: .interSemibold,
            size: 14
        )
        static let firstBenefitTop: CGFloat = 16
        static let benefitRowHeight: CGFloat = 16
        static let benefitRowSpacing: CGFloat = 16
        static let benefitIconSize: CGFloat = 16
        static let benefitIconTextSpacing: CGFloat = 8
        static let benefitFont = FontSpec(role: .interRegular, size: 13)

        static let historyTop: CGFloat = 16
        static let historyTitleHeight: CGFloat = 20
        static let historyTitleFont = FontSpec(
            role: .interSemibold,
            size: 16
        )
        static let firstDateTop: CGFloat = 16
        static let dateHeight: CGFloat = 20
        static let dateFont = FontSpec(role: .interMedium, size: 12)
        static let rowTop: CGFloat = 12
        static let rowHeight: CGFloat = 20
        static let nextDateTop: CGFloat = 24
        static let historyIconSize: CGFloat = 16
        static let historyIconTextSpacing: CGFloat = 8
        static let historyLabelFont = FontSpec(
            role: .interRegular,
            size: 14
        )
        static let historyDeltaFont = FontSpec(
            role: .sansationBold,
            size: 14
        )
    }

    enum Copy {
        static let navigationTitle = "Credits"
        static let summaryTitle = "Your Credits"
        static let descriptionLine1 =
            "Earn credits by checking in daily and inviting friends."
        static let descriptionLine2 =
            "Spend them on premium features as they roll out."
        static let cardTitle = "What credits unlock"
        static let historyTitle = "History"
    }

    @Environment(\.dismiss) private var dismiss
    @State private var model: CreditsFeatureModel

    @MainActor
    init() {
        let calendar = Calendar.autoupdatingCurrent
        let source = CreditsDesignMockDataSource(calendar: calendar)
        _model = State(initialValue: CreditsFeatureModel(
            dataSource: source,
            calendar: calendar,
            referenceDate: source.referenceDate
        ))
    }

    @MainActor
    init(model: CreditsFeatureModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        VStack(spacing: 0) {
            navigationBar

            PaginatedScrollView(
                canLoadMore: model.canLoadMore,
                isLoadingMore: model.isLoadingMore,
                onLoadMore: model.loadMore
            ) {
                scrollContent
            }
        }
        .background(MavioUI.Colors.background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .preferredColorScheme(.dark)
        .task { model.start() }
        .onDisappear { model.cancel() }
    }

    private var navigationBar: some View {
        VStack(spacing: 0) {
            ZStack {
                Text(Copy.navigationTitle)
                    .font(Metrics.navigationFont.font)
                    .foregroundStyle(.white)
                    .tracking(Metrics.letterSpacing)

                HStack(spacing: 0) {
                    Button {
                        model.cancel()
                        dismiss()
                    } label: {
                        Image(MavioUI.Assets.iconNavBack)
                            .resizable()
                            .renderingMode(.original)
                            .scaledToFit()
                            .frame(
                                width: Metrics.backIconSize,
                                height: Metrics.backIconSize
                            )
                            .frame(
                                width: Metrics.backHitSize,
                                height: Metrics.backHitSize
                            )
                    }
                    .buttonStyle(.plain)
                    .padding(
                        .leading,
                        Metrics.backVisualLeading
                            - (Metrics.backHitSize - Metrics.backIconSize) / 2
                    )

                    Spacer(minLength: 0)
                }
            }
            .frame(height: Metrics.navigationHeight)
            .background(
                Metrics.navigationColor.color
                    .ignoresSafeArea(edges: .top)
            )

            Rectangle()
                .fill(Metrics.dividerColor.color)
                .frame(height: Metrics.navigationDividerHeight)
        }
    }

    private var scrollContent: some View {
        LazyVStack(alignment: .leading, spacing: 0) {
            summaryTitle
            balanceRow
            description
            benefitCard
            history
        }
    }
}
~~~

- [ ] **Step 5: Implement summary and the structural-gradient card**

Append this CreditsView extension in the same file:

~~~swift
private extension CreditsView {
    var summaryTitle: some View {
        Text(Copy.summaryTitle)
            .font(Metrics.summaryFont.font)
            .foregroundStyle(MavioUI.Colors.textSecondary)
            .tracking(Metrics.letterSpacing)
            .lineLimit(1)
            .frame(height: Metrics.summaryTitleHeight)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Metrics.horizontalInset)
            .padding(.top, Metrics.summaryTop)
    }

    var balanceRow: some View {
        HStack(spacing: Metrics.balanceSpacing) {
            Image(MavioUI.Assets.creditBalanceSparkles)
                .resizable()
                .renderingMode(.original)
                .scaledToFit()
                .frame(
                    width: Metrics.balanceIconSize,
                    height: Metrics.balanceIconSize
                )

            Text(String(model.balance))
                .font(Metrics.balanceFont.font)
                .foregroundStyle(MavioUI.Colors.primary)
                .tracking(Metrics.letterSpacing)
                .lineLimit(1)
                .frame(height: Metrics.balanceRowHeight)
        }
        .frame(
            maxWidth: .infinity,
            minHeight: Metrics.balanceRowHeight,
            maxHeight: Metrics.balanceRowHeight,
            alignment: .leading
        )
        .padding(.horizontal, Metrics.horizontalInset)
        .padding(.top, Metrics.balanceTop)
    }

    var description: some View {
        VStack(alignment: .leading, spacing: 0) {
            descriptionLine(Copy.descriptionLine1)
            descriptionLine(Copy.descriptionLine2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Metrics.horizontalInset)
        .padding(.top, Metrics.descriptionTop)
    }

    func descriptionLine(_ copy: String) -> some View {
        Text(copy)
            .font(Metrics.descriptionFont.font)
            .foregroundStyle(MavioUI.Colors.textSecondary)
            .tracking(Metrics.letterSpacing)
            .lineLimit(1)
            .frame(height: Metrics.descriptionLineHeight)
    }

    var benefitCard: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: Metrics.cardOuterRadius)
                .fill(
                    LinearGradient(
                        gradient: Gradient(stops: [
                            .init(
                                color: Metrics.cardGradientStartColor.color,
                                location: Metrics.cardGradientStartLocation
                            ),
                            .init(
                                color: Metrics.cardGradientEndColor.color,
                                location: Metrics.cardGradientEndLocation
                            )
                        ]),
                        startPoint: UnitPoint(
                            x: Metrics.cardGradientStartX,
                            y: Metrics.cardGradientStartY
                        ),
                        endPoint: UnitPoint(
                            x: Metrics.cardGradientEndX,
                            y: Metrics.cardGradientEndY
                        )
                    )
                )

            RoundedRectangle(cornerRadius: Metrics.cardInnerRadius)
                .fill(Metrics.cardFillColor.color)
                .padding(Metrics.cardBorderWidth)

            VStack(alignment: .leading, spacing: 0) {
                Text(Copy.cardTitle)
                    .font(Metrics.cardTitleFont.font)
                    .foregroundStyle(MavioUI.Colors.textSecondary)
                    .tracking(Metrics.letterSpacing)
                    .lineLimit(1)
                    .frame(height: Metrics.cardTitleHeight)

                VStack(alignment: .leading, spacing: Metrics.benefitRowSpacing) {
                    ForEach(model.benefits) { benefit in
                        benefitRow(benefit)
                    }
                }
                .padding(.top, Metrics.firstBenefitTop)
            }
            .padding(.top, Metrics.cardTitleTop)
            .padding(.horizontal, Metrics.cardHorizontalInset)
        }
        .frame(height: Metrics.cardHeight)
        .padding(.horizontal, Metrics.horizontalInset)
        .padding(.top, Metrics.cardTop)
    }

    func benefitRow(_ benefit: CreditsBenefit) -> some View {
        HStack(spacing: Metrics.benefitIconTextSpacing) {
            Image(benefitAssetName(for: benefit.kind))
                .resizable()
                .renderingMode(.original)
                .scaledToFit()
                .frame(
                    width: Metrics.benefitIconSize,
                    height: Metrics.benefitIconSize
                )

            Text(benefit.title)
                .font(Metrics.benefitFont.font)
                .foregroundStyle(.white)
                .tracking(Metrics.letterSpacing)
                .lineLimit(1)
        }
        .frame(height: Metrics.benefitRowHeight)
    }

    func benefitAssetName(for kind: CreditsBenefitKind) -> String {
        switch kind {
        case .aiCoach:
            MavioUI.Assets.iconCreditUnlockAICoach
        case .highlightReels:
            MavioUI.Assets.iconCreditUnlockHighlightReels
        case .cloudStorage:
            MavioUI.Assets.iconCreditUnlockCloudStorage
        case .swag:
            MavioUI.Assets.iconCreditUnlockSwagBox
        case .ballMachine:
            MavioUI.Assets.iconCreditUnlockVolosMachine
        }
    }
}
~~~

- [ ] **Step 6: Implement History grouping and exact row geometry**

Append:

~~~swift
private extension CreditsView {
    var history: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(Copy.historyTitle)
                .font(Metrics.historyTitleFont.font)
                .foregroundStyle(.white)
                .tracking(Metrics.letterSpacing)
                .lineLimit(1)
                .frame(height: Metrics.historyTitleHeight)
                .padding(.horizontal, Metrics.horizontalInset)

            ForEach(Array(model.sections.enumerated()), id: \.element.id) {
                index, section in
                historySection(section)
                    .padding(
                        .top,
                        index == 0
                            ? Metrics.firstDateTop
                            : Metrics.nextDateTop
                    )
            }
        }
        .padding(.top, Metrics.historyTop)
    }

    func historySection(_ section: CreditsHistorySection) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(section.title)
                .font(Metrics.dateFont.font)
                .foregroundStyle(MavioUI.Colors.textSecondary)
                .tracking(Metrics.letterSpacing)
                .lineLimit(1)
                .frame(height: Metrics.dateHeight)
                .padding(.horizontal, Metrics.horizontalInset)

            ForEach(section.records) { record in
                historyRow(record)
                    .padding(.top, Metrics.rowTop)
            }
        }
    }

    func historyRow(_ record: CreditsHistoryRecord) -> some View {
        HStack(spacing: 0) {
            historyIcon(record)
                .frame(
                    width: Metrics.historyIconSize,
                    height: Metrics.historyIconSize
                )

            Text(record.reason)
                .font(Metrics.historyLabelFont.font)
                .foregroundStyle(.white)
                .tracking(Metrics.letterSpacing)
                .lineLimit(1)
                .padding(.leading, Metrics.historyIconTextSpacing)

            Spacer(minLength: 0)

            Text(record.deltaText)
                .font(Metrics.historyDeltaFont.font)
                .foregroundStyle(MavioUI.Colors.primary)
                .tracking(Metrics.letterSpacing)
                .lineLimit(1)
        }
        .frame(height: Metrics.rowHeight)
        .padding(.horizontal, Metrics.horizontalInset)
    }

    @ViewBuilder
    func historyIcon(_ record: CreditsHistoryRecord) -> some View {
        switch record.kind {
        case .some(.dailyCheckIn):
            Image(MavioUI.Assets.iconCreditHistoryCheckIn)
                .resizable()
                .renderingMode(.original)
                .scaledToFit()
        case .some(.friendJoined):
            Image(MavioUI.Assets.creditHistoryFriendJoined)
                .resizable()
                .renderingMode(.original)
                .scaledToFit()
        case .none:
            Color.clear
        }
    }
}
~~~

This yields the approved divider-relative vertical tops:
16, 43, 95, 143, 367, 403, 435, 479, 511, 543, 587, 619,
and 651pt, with the baseline final row ending at 671pt.

- [ ] **Step 7: Run the focused view and model tests**

Run:

~~~bash
xcodebuild test \
  -project Mavio.xcodeproj \
  -scheme Mavio \
  -destination 'platform=iOS Simulator,id=76E33707-B778-4B7D-8364-A16CBD9C030F' \
  -only-testing:MavioTests/CreditsViewTests \
  -only-testing:MavioTests/CreditsFeatureModelTests \
  -only-testing:MavioTests/CreditsPaginationTests \
  CODE_SIGNING_ALLOWED=NO
~~~

Expected: all three Credits test classes pass. No initial spinner, empty copy,
error copy, end copy, row action, or bottom padding appears.

- [ ] **Step 8: Commit the page**

~~~bash
git add \
  Mavio/Features/Credits/CreditsView.swift \
  MavioTests/CreditsViewTests.swift
git commit -m "feat: build credits page"
~~~

---

### Task 7: Home and Profile Credits navigation

**Files:**

- Modify: Mavio/Features/Analysis/HomeAnalysisFlow.swift
- Modify: Mavio/App/HomeView.swift
- Modify: Mavio/App/MainTabView.swift
- Modify: MavioTests/MavioUITests.swift

**Interfaces:**

- Consumes:
  - CreditsView()
  - the existing Home NavigationStack and HomeAnalysisFlow
  - the existing Profile NavigationStack and Credits header
- Produces:
  - HomeRoute.credits and HomeAnalysisFlow.showCredits()
  - ProfileRoute.credits and an independently owned Profile path
  - MainTabView.shouldShowTabBar(...)
  - the approved 22pt Home and 44pt Profile entry hit rectangles

- [ ] **Step 1: Add failing route, tab-bar, and hit-area tests**

Add these assertions to testHomeMetricsMatchDesignSpec():

~~~swift
        XCTAssertEqual(HomeView.Metrics.creditIconSize, 14)
        XCTAssertEqual(HomeView.Metrics.creditIconTextSpacing, 4)
        XCTAssertEqual(HomeView.Metrics.creditHitHeight, 22)
        XCTAssertEqual(HomeView.Metrics.creditHitHorizontalExpansion, 10)
~~~

Add these assertions to testProfileMetricsMatchDesignSpec():

~~~swift
        XCTAssertEqual(ProfileView.Metrics.creditsValueHeight, 27)
        XCTAssertEqual(ProfileView.Metrics.creditsHitHeight, 44)
        XCTAssertEqual(
            ProfileView.Metrics.creditsHitHorizontalExpansion,
            10
        )
        XCTAssertEqual(ProfileView.Metrics.creditsHitVerticalExpansion, 8.5)
~~~

Add these tests inside MavioUITests:

~~~swift
    @MainActor
    func testHomeCreditsRouteAppendsDestination() {
        let flow = HomeAnalysisFlow()

        flow.showCredits()

        XCTAssertEqual(flow.path, [.credits])
    }

    func testTabBarVisibilityUsesOnlyTheSelectedPath() {
        XCTAssertTrue(MainTabView.shouldShowTabBar(
            selectedTab: .home,
            homePathIsEmpty: true,
            profilePathIsEmpty: false
        ))
        XCTAssertFalse(MainTabView.shouldShowTabBar(
            selectedTab: .home,
            homePathIsEmpty: false,
            profilePathIsEmpty: true
        ))
        XCTAssertTrue(MainTabView.shouldShowTabBar(
            selectedTab: .profile,
            homePathIsEmpty: false,
            profilePathIsEmpty: true
        ))
        XCTAssertFalse(MainTabView.shouldShowTabBar(
            selectedTab: .profile,
            homePathIsEmpty: true,
            profilePathIsEmpty: false
        ))
    }
~~~

In testCompletionNavigationRequiresExactVisibleUploadRoute(), add the Credits
case before assigning the matching analysis route:

~~~swift
        flow.path = [.credits]
        XCTAssertFalse(flow.showClipsAfterCompletion(completedSessionID))
        XCTAssertEqual(flow.path, [.credits])
~~~

- [ ] **Step 2: Run the existing UI contract test and verify the red state**

Run:

~~~bash
xcodebuild test \
  -project Mavio.xcodeproj \
  -scheme Mavio \
  -destination 'platform=iOS Simulator,id=76E33707-B778-4B7D-8364-A16CBD9C030F' \
  -only-testing:MavioTests/MavioUITests \
  CODE_SIGNING_ALLOWED=NO
~~~

Expected: compilation fails because the Credits routes, hit metrics, and
selected-path predicate do not exist.

- [ ] **Step 3: Add the Home route and exact Home hit rectangle**

Add the Credits case to HomeRoute:

~~~swift
enum HomeRoute: Hashable {
    case videoPicker
    case analysis(UUID)
    case clips(UUID)
    case credits
}
~~~

Add this intent beside showPicker() in HomeAnalysisFlow:

~~~swift
    func showCredits() {
        path.append(.credits)
    }
~~~

Add these metrics beside the existing Home Credits metrics:

~~~swift
        static let creditHitHeight: CGFloat = 22
        static let creditHitHorizontalExpansion: CGFloat = 10
~~~

Replace only the existing Home Credits Button with:

~~~swift
            Button(action: flow.showCredits) {
                HStack(spacing: Metrics.creditIconTextSpacing) {
                    Image(MavioUI.Assets.iconSparkles)
                        .resizable()
                        .scaledToFit()
                        .frame(
                            width: Metrics.creditIconSize,
                            height: Metrics.creditIconSize
                        )

                    Text(Copy.creditCount)
                        .font(MavioUI.Typography.sansation(
                            Metrics.creditFontSize
                        ))
                        .foregroundStyle(MavioUI.Colors.primary)
                }
                .frame(height: Metrics.creditHitHeight)
                .padding(
                    .horizontal,
                    Metrics.creditHitHorizontalExpansion
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(
                .horizontal,
                -Metrics.creditHitHorizontalExpansion
            )
~~~

The outer negative padding preserves the approved visible 24pt right inset;
the Button label itself remains the expanded 22pt by visible-width-plus-20pt
clickable rectangle.

- [ ] **Step 4: Add independent destinations and the selected-path tab-bar rule**

Add this file-scope route below the imports in MainTabView.swift:

~~~swift
enum ProfileRoute: Hashable {
    case credits
}
~~~

Change MainTabView.Tab to internal visibility and add the Profile path:

~~~swift
    enum Tab: Hashable {
        case home
        case profile
    }

    @State private var selectedTab: Tab = .home
    @State private var coordinator = AnalysisSessionCoordinator()
    @State private var flow = HomeAnalysisFlow()
    @State private var profilePath: [ProfileRoute] = []
~~~

Add this pure predicate before body:

~~~swift
    static func shouldShowTabBar(
        selectedTab: Tab,
        homePathIsEmpty: Bool,
        profilePathIsEmpty: Bool
    ) -> Bool {
        switch selectedTab {
        case .home:
            homePathIsEmpty
        case .profile:
            profilePathIsEmpty
        }
    }
~~~

Add the Home destination case to the existing switch:

~~~swift
                                case .credits:
                                    CreditsView()
~~~

Replace the Profile NavigationStack block with:

~~~swift
                    NavigationStack(path: $profilePath) {
                        ProfileRootView(coordinator: coordinator)
                            .navigationDestination(
                                for: ProfileRoute.self
                            ) { route in
                                switch route {
                                case .credits:
                                    CreditsView()
                                }
                            }
                    }
                    .tag(Tab.profile)
                    .toolbar(.hidden, for: .tabBar)
~~~

Replace the tab-bar condition with:

~~~swift
                if Self.shouldShowTabBar(
                    selectedTab: selectedTab,
                    homePathIsEmpty: flow.path.isEmpty,
                    profilePathIsEmpty: profilePath.isEmpty
                ) {
                    tabBar(
                        safeAreaBottom: geometry.safeAreaInsets.bottom
                    )
                }
~~~

Each destination evaluation constructs CreditsView() again, so Home and
Profile never share a model, state, cache, or scroll position.

- [ ] **Step 5: Make only the Profile value group clickable**

Add these metrics beside the existing Profile Credits metrics:

~~~swift
        static let creditsValueHeight: CGFloat = 27
        static let creditsHitHeight: CGFloat = 44
        static let creditsHitHorizontalExpansion: CGFloat = 10
        static let creditsHitVerticalExpansion: CGFloat =
            (creditsHitHeight - creditsValueHeight) / 2
~~~

Replace creditsHeader with:

~~~swift
    private var creditsHeader: some View {
        HStack(spacing: 0) {
            Text(Copy.creditsTitle)
                .font(MavioUI.Typography.inter(
                    MavioUI.Typography.Size.caption,
                    weight: .medium
                ))
                .foregroundStyle(MavioUI.Colors.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(height: 15)

            Image(MavioUI.Assets.iconInfoMuted)
                .resizable()
                .scaledToFit()
                .frame(
                    width: Metrics.creditsInfoIconSize,
                    height: Metrics.creditsInfoIconSize
                )
                .padding(
                    .leading,
                    Metrics.creditsHeaderIconSpacing
                )

            Spacer(minLength: 0)

            NavigationLink(value: ProfileRoute.credits) {
                HStack(spacing: 0) {
                    Image(MavioUI.Assets.iconCreditsSparkles)
                        .resizable()
                        .scaledToFit()
                        .frame(
                            width: Metrics.creditsSparklesIconSize,
                            height: Metrics.creditsSparklesIconSize
                        )

                    Text(Copy.creditsValue)
                        .font(MavioUI.Typography.sansation(
                            24,
                            weight: .bold
                        ))
                        .foregroundStyle(MavioUI.Colors.primary)
                        .lineLimit(1)
                        .frame(height: Metrics.creditsValueHeight)
                        .padding(
                            .leading,
                            Metrics.creditsValueIconSpacing
                        )

                    Image(MavioUI.Assets.iconRowDisclosure)
                        .resizable()
                        .scaledToFit()
                        .frame(
                            width: Metrics.disclosureSize,
                            height: Metrics.disclosureSize
                        )
                        .padding(
                            .leading,
                            Metrics.creditsValueIconSpacing
                        )
                }
                .frame(height: Metrics.creditsValueHeight)
                .padding(
                    .horizontal,
                    Metrics.creditsHitHorizontalExpansion
                )
                .frame(height: Metrics.creditsHitHeight)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(
                .horizontal,
                -Metrics.creditsHitHorizontalExpansion
            )
            .padding(
                .vertical,
                -Metrics.creditsHitVerticalExpansion
            )
        }
        .frame(maxWidth: .infinity)
    }
~~~

The negative layout padding keeps the visible group in its existing 27pt
slot. The left title and info icon remain outside NavigationLink, while the
link label owns the centered 44pt by visible-width-plus-20pt hit rectangle.

- [ ] **Step 6: Add destination hosting coverage**

Replace testMainViewsLoadInHostingController() with:

~~~swift
    @MainActor
    func testMainViewsLoadInHostingController() {
        XCTAssertNotNil(UIHostingController(rootView: MainTabView()).view)
        XCTAssertNotNil(UIHostingController(
            rootView: NavigationStack {
                HomeView(
                    coordinator: AnalysisSessionCoordinator(),
                    flow: HomeAnalysisFlow()
                )
            }
        ).view)
        XCTAssertNotNil(UIHostingController(
            rootView: NavigationStack(
                path: .constant([ProfileRoute.credits])
            ) {
                ProfileView()
                    .navigationDestination(
                        for: ProfileRoute.self
                    ) { route in
                        switch route {
                        case .credits:
                            CreditsView()
                        }
                    }
            }
        ).view)
        XCTAssertNotNil(UIHostingController(
            rootView: NavigationStack {
                CreditsView()
            }
        ).view)
    }
~~~

- [ ] **Step 7: Run route, view, and model tests and verify green**

Run:

~~~bash
xcodebuild test \
  -project Mavio.xcodeproj \
  -scheme Mavio \
  -destination 'platform=iOS Simulator,id=76E33707-B778-4B7D-8364-A16CBD9C030F' \
  -only-testing:MavioTests/MavioUITests \
  -only-testing:MavioTests/CreditsViewTests \
  -only-testing:MavioTests/CreditsFeatureModelTests \
  -only-testing:MavioTests/CreditsPaginationTests \
  CODE_SIGNING_ALLOWED=NO
~~~

Expected: all four test classes pass; Credits does not participate in the
analysis-completion route transition.

- [ ] **Step 8: Commit both entry paths**

~~~bash
git add \
  Mavio/Features/Analysis/HomeAnalysisFlow.swift \
  Mavio/App/HomeView.swift \
  Mavio/App/MainTabView.swift \
  MavioTests/MavioUITests.swift
git commit -m "feat: open credits from main tabs"
~~~

---

### Task 8: Automated verification and user-owned visual acceptance

**Files:**

- Verify only; change source only for a concrete review or verification defect.

**Interfaces:**

- Confirms the complete feature against the approved specification.
- Produces a simulator build for the user's actual visual acceptance.
- Does not merge or modify the target codex/ui-design-tokens worktree.

- [ ] **Step 1: Request a spec-and-code review before final verification**

Use superpowers:requesting-code-review against the implementation diff from
38bf0603d23cb07709fd1f2605573ef52cffc886 through HEAD. Review both the
approved design specification and implementation plan. Fix only concrete
findings, rerun their focused tests, and commit any resulting corrections as:

~~~bash
git add \
  Mavio/App/HomeView.swift \
  Mavio/App/MainTabView.swift \
  Mavio/Design/MavioUI.swift \
  Mavio/Design/PaginatedScrollView.swift \
  Mavio/Features/Analysis/HomeAnalysisFlow.swift \
  Mavio/Features/Credits \
  Mavio/Assets.xcassets/icon_credit_*.imageset \
  MavioTests/CreditsFeatureModelTests.swift \
  MavioTests/CreditsPaginationTests.swift \
  MavioTests/CreditsViewTests.swift \
  MavioTests/MavioUITests.swift
git diff --cached --check
git commit -m "fix: address credits implementation review"
~~~

If the review finds no defect, create no empty commit.

- [ ] **Step 2: Verify asset dimensions and repository boundaries**

Run:

~~~bash
sips -g pixelWidth -g pixelHeight \
  Mavio/Assets.xcassets/icon_credit_*.imageset/*.png

git diff --check \
  38bf0603d23cb07709fd1f2605573ef52cffc886...HEAD

git diff --submodule=short \
  38bf0603d23cb07709fd1f2605573ef52cffc886...HEAD \
  -- Packages/MavioNetwork

git status --short -- Packages/MavioNetwork
~~~

Expected: all Credits PNGs are the approved 16/32/48px scale triplets,
git diff --check is silent, and both MavioNetwork commands are silent.

- [ ] **Step 3: Run all affected app tests**

Run:

~~~bash
xcodebuild test \
  -project Mavio.xcodeproj \
  -scheme Mavio \
  -destination 'platform=iOS Simulator,id=76E33707-B778-4B7D-8364-A16CBD9C030F' \
  -only-testing:MavioTests/MavioUITests \
  -only-testing:MavioTests/CreditsViewTests \
  -only-testing:MavioTests/CreditsFeatureModelTests \
  -only-testing:MavioTests/CreditsPaginationTests \
  CODE_SIGNING_ALLOWED=NO
~~~

Expected: every affected test passes with zero failures.

- [ ] **Step 4: Build the complete app for the iOS Simulator**

Run:

~~~bash
xcodebuild build \
  -project Mavio.xcodeproj \
  -scheme Mavio \
  -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath /tmp/mavio-credits-derived-data \
  CODE_SIGNING_ALLOWED=NO
~~~

Expected: BUILD SUCCEEDED.

- [ ] **Step 5: Apply the verification-before-completion gate**

Use superpowers:verification-before-completion. Record the fresh test count,
test result, build result, current HEAD, and git status. Do not claim visual
parity from automated checks and do not proceed to integration yet.

- [ ] **Step 6: Install and launch the exact build for visual acceptance**

Run:

~~~bash
xcrun simctl boot \
  76E33707-B778-4B7D-8364-A16CBD9C030F 2>/dev/null || true
xcrun simctl bootstatus \
  76E33707-B778-4B7D-8364-A16CBD9C030F -b
xcrun simctl install \
  76E33707-B778-4B7D-8364-A16CBD9C030F \
  /tmp/mavio-credits-derived-data/Build/Products/Debug-iphonesimulator/Mavio.app
SIMCTL_CHILD_MAVIO_DEBUG_SHOW_MAIN=1 \
SIMCTL_CHILD_MAVIO_DEBUG_USER_ID=credits-visual \
xcrun simctl launch --terminate-running-process \
  76E33707-B778-4B7D-8364-A16CBD9C030F \
  com.mavio.green
~~~

Ask the user to verify both entry hit areas, return through the custom 44pt
back button, return through the system interactive edge-swipe, tab-bar
restoration after both pop paths, the stable loaded 375x812 portrait layout,
landscape scrolling, and the stable 55-row result after reaching the content
end. Initial 0/empty publication and
the intentionally transient later-page spinner remain automated-test
contracts because the approved asynchronous Mock has no artificial delay and
may complete before either state is visible for a full frame. The user is the
only visual acceptance authority for visible output. Stop here until the user
explicitly approves the running build.

---

### Task 9: Safely integrate into codex/ui-design-tokens

**Files:**

- Merge commits only after user visual approval and a clean target worktree.
- Target worktree:
  /Users/leoqin/Developer/Mavio/mavio_ios/.worktrees/ui-design-tokens

**Interfaces:**

- Consumes the reviewed, verified codex/credits-page branch.
- Produces a non-fast-forward merge into codex/ui-design-tokens.
- Never stashes, overwrites, stages, or commits unrelated target changes.

- [ ] **Step 1: Confirm both mandatory integration gates**

Require explicit user visual approval from Task 8. Then run:

~~~bash
git status --short
git branch --show-current
git -C /Users/leoqin/Developer/Mavio/mavio_ios/.worktrees/ui-design-tokens \
  status --short
git -C /Users/leoqin/Developer/Mavio/mavio_ios/.worktrees/ui-design-tokens \
  branch --show-current
~~~

Expected: the source worktree is clean on codex/credits-page and the target
worktree is clean on codex/ui-design-tokens. Stop on any mismatch: a dirty
source, the wrong source branch, a dirty target, or the wrong target branch.
Report the exact status paths and observed branch names. Do not merge, stash,
clean, reset, switch, stage, or commit in either mismatched worktree.

- [ ] **Step 2: Merge only when the target worktree is clean**

From the target worktree, run:

~~~bash
git merge --no-ff codex/credits-page -m "merge: add credits page"
~~~

If Git reports a conflict, stop the normal sequence and use
superpowers:resolving-merge-conflicts before changing any conflicted file.

- [ ] **Step 3: Re-run the affected tests in the merged target**

Run from the target worktree:

~~~bash
xcodebuild test \
  -project Mavio.xcodeproj \
  -scheme Mavio \
  -destination 'platform=iOS Simulator,id=76E33707-B778-4B7D-8364-A16CBD9C030F' \
  -only-testing:MavioTests/MavioUITests \
  -only-testing:MavioTests/CreditsViewTests \
  -only-testing:MavioTests/CreditsFeatureModelTests \
  -only-testing:MavioTests/CreditsPaginationTests \
  CODE_SIGNING_ALLOWED=NO

xcodebuild build \
  -project Mavio.xcodeproj \
  -scheme Mavio \
  -destination 'generic/platform=iOS Simulator' \
  CODE_SIGNING_ALLOWED=NO
~~~

Expected: all affected tests pass and BUILD SUCCEEDED from the integrated
branch.

- [ ] **Step 4: Verify the final merge without pushing**

Run:

~~~bash
git status --short
git log -1 --oneline
~~~

Expected: status is clean and HEAD is the Credits merge commit. Do not push;
no remote publication was requested.
