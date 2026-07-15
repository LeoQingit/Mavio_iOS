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
    @ObservationIgnored private var pageTask: Task<Void, Never>?
    @ObservationIgnored private var pageRequestID: UUID?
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
        pageTask?.cancel()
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

        if case .loading(let cursor) = paginationPhase {
            paginationPhase = .failed(cursor: cursor)
        }
        pageRequestID = nil
        pageTask?.cancel()
        pageTask = nil
    }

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
