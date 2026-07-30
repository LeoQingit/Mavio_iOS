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
        case ready(cursor: String)
        case loading(cursor: String)
        case failed(cursor: String)
        case exhausted
    }

    static let pageSize = 50

    private(set) var records: [CreditsHistoryRecord] = []
    private(set) var sections: [CreditsHistorySection] = []
    private(set) var initialPhase: InitialPhase = .idle
    private(set) var paginationPhase: PaginationPhase = .unavailable

    let benefits = CreditsBenefit.designValues

    @ObservationIgnored private let dataSource: any CreditsDataSource
    @ObservationIgnored private let calendar: Calendar
    @ObservationIgnored private let locale: Locale
    @ObservationIgnored private let referenceDate: Date
    @ObservationIgnored private let onToast:
        @MainActor @Sendable (String, MavioToastStyle) -> Void
    @ObservationIgnored private var seenIDs: Set<String> = []
    @ObservationIgnored private var reloadTask: Task<Void, Never>?
    @ObservationIgnored private var reloadRequestID: UUID?
    @ObservationIgnored private var pageTask: Task<Void, Never>?
    @ObservationIgnored private var pageRequestID: UUID?
    @ObservationIgnored private var isTerminated = false

    init(
        dataSource: any CreditsDataSource,
        calendar: Calendar = .autoupdatingCurrent,
        locale: Locale = Locale(identifier: "en_US_POSIX"),
        referenceDate: Date = .now,
        onToast: @escaping @MainActor @Sendable
            (String, MavioToastStyle) -> Void = { _, _ in }
    ) {
        self.dataSource = dataSource
        self.calendar = calendar
        self.locale = locale
        self.referenceDate = referenceDate
        self.onToast = onToast
    }

    deinit {
        reloadTask?.cancel()
        pageTask?.cancel()
    }

    var canLoadMore: Bool {
        if case .ready = paginationPhase { return true }
        return false
    }

    var isLoadingMore: Bool {
        if case .loading = paginationPhase { return true }
        return false
    }

    func start() {
        guard !isTerminated, initialPhase == .idle else { return }
        beginReload()
    }

    func refresh() async {
        guard !isTerminated else { return }
        if reloadTask == nil {
            beginReload()
        }
        await reloadTask?.value
    }

    func cancel() {
        isTerminated = true
        reloadRequestID = nil
        reloadTask?.cancel()
        reloadTask = nil
        if initialPhase == .loading {
            initialPhase = .failed
        }

        pageRequestID = nil
        pageTask?.cancel()
        pageTask = nil
        if case .loading(let cursor) = paginationPhase {
            paginationPhase = .failed(cursor: cursor)
        }
    }

    func loadMore() {
        guard !isTerminated, case .ready(let cursor) = paginationPhase else {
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

    private func beginReload() {
        pageRequestID = nil
        pageTask?.cancel()
        pageTask = nil
        paginationPhase = .unavailable
        initialPhase = .loading

        let requestID = UUID()
        reloadRequestID = requestID
        let dataSource = dataSource
        reloadTask = Task { @MainActor [weak self] in
            do {
                let page = try await dataSource.fetchHistory(
                    last: nil,
                    limit: Self.pageSize
                )
                self?.applyReload(rawPage: page, requestID: requestID)
            } catch is CancellationError {
                self?.finishReloadCancellation(requestID: requestID)
            } catch {
                self?.finishReloadFailure(requestID: requestID)
            }
        }
    }

    private func applyReload(
        rawPage: [CreditsHistoryRecord],
        requestID: UUID
    ) {
        guard reloadRequestID == requestID, !Task.isCancelled else { return }

        let uniquePage = Self.unique(rawPage, excluding: [])
        records = uniquePage
        seenIDs = Set(uniquePage.map(\.id))
        sections = makeSections(from: uniquePage)
        initialPhase = .loaded
        paginationPhase = Self.nextPhase(
            rawPage: rawPage,
            requestedCursor: nil
        )
        reloadRequestID = nil
        reloadTask = nil
    }

    private func finishReloadFailure(requestID: UUID) {
        guard reloadRequestID == requestID else { return }
        initialPhase = .failed
        paginationPhase = .unavailable
        reloadRequestID = nil
        reloadTask = nil
        onToast("Unable to load credit history.", .warning)
    }

    private func finishReloadCancellation(requestID: UUID) {
        guard reloadRequestID == requestID else { return }
        initialPhase = .failed
        paginationPhase = .unavailable
        reloadRequestID = nil
        reloadTask = nil
    }

    private func applyPage(
        rawPage: [CreditsHistoryRecord],
        requestedCursor: String,
        requestID: UUID
    ) {
        guard pageRequestID == requestID, !Task.isCancelled else { return }

        let uniquePage = Self.unique(rawPage, excluding: seenIDs)
        records.append(contentsOf: uniquePage)
        seenIDs.formUnion(uniquePage.map(\.id))
        sections = makeSections(from: records)
        paginationPhase = Self.nextPhase(
            rawPage: rawPage,
            requestedCursor: requestedCursor
        )
        pageRequestID = nil
        pageTask = nil
    }

    private func finishPageFailure(
        cursor: String,
        requestID: UUID
    ) {
        guard pageRequestID == requestID else { return }
        paginationPhase = .failed(cursor: cursor)
        pageRequestID = nil
        pageTask = nil
        onToast("Unable to load more credit history.", .warning)
    }

    private func finishPageCancellation(
        cursor: String,
        requestID: UUID
    ) {
        guard pageRequestID == requestID else { return }
        paginationPhase = .failed(cursor: cursor)
        pageRequestID = nil
        pageTask = nil
    }

    private static func nextPhase(
        rawPage: [CreditsHistoryRecord],
        requestedCursor: String?
    ) -> PaginationPhase {
        guard rawPage.count == pageSize,
              let cursor = rawPage.last?.id,
              cursor != requestedCursor else {
            return .exhausted
        }
        return .ready(cursor: cursor)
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
        excluding existingIDs: Set<String>
    ) -> [CreditsHistoryRecord] {
        var seen = existingIDs
        return records.filter { seen.insert($0.id).inserted }
    }
}
