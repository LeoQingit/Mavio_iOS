//  SessionEpochController.swift
//  Copyright (c) 2026 李佳楠. All rights reserved.

import Foundation
@_spi(SessionEpochFencing) import MavioNetwork

struct SessionEpochTransition: Equatable, Sendable {
    let epoch: NetworkSessionEpoch
    fileprivate let id: UUID
}

final class SessionEpochController: NetworkRequestEpochLeaseProviding, @unchecked Sendable {
    private enum AdmissionState {
        case open(NetworkSessionEpoch)
        case transitioning(SessionEpochTransition)
        case closed
    }

    private let lock = NSLock()
    private let afterClosingAdmissionBeforeRetiringLeasesForTesting: @Sendable () -> Void
    private let beforeInvokingRetiredLeaseCancellationsForTesting: @Sendable () -> Void
    private let afterContendedLeaseCheckForTesting: @Sendable () -> Void
    private let afterContendedLeaseFinishForTesting: @Sendable () -> Void
    private var state = AdmissionState.open(NetworkSessionEpoch(rawValue: 0))
    private var leases: [UUID: SessionEpochLease] = [:]

    init(
        afterClosingAdmissionBeforeRetiringLeasesForTesting: @escaping @Sendable () -> Void = {},
        beforeInvokingRetiredLeaseCancellationsForTesting: @escaping @Sendable () -> Void = {},
        afterContendedLeaseCheckForTesting: @escaping @Sendable () -> Void = {},
        afterContendedLeaseFinishForTesting: @escaping @Sendable () -> Void = {}
    ) {
        self.afterClosingAdmissionBeforeRetiringLeasesForTesting =
            afterClosingAdmissionBeforeRetiringLeasesForTesting
        self.beforeInvokingRetiredLeaseCancellationsForTesting =
            beforeInvokingRetiredLeaseCancellationsForTesting
        self.afterContendedLeaseCheckForTesting = afterContendedLeaseCheckForTesting
        self.afterContendedLeaseFinishForTesting = afterContendedLeaseFinishForTesting
    }

    func acquireNetworkRequestEpochLease() throws -> any NetworkRequestEpochLease {
        lock.lock()
        defer { lock.unlock() }

        guard case .open(let epoch) = state else {
            throw CancellationError()
        }

        let id = UUID()
        let lease = SessionEpochLease(
            epoch: epoch,
            requestCheckActive: { [weak self] lease in
                guard let self else { throw CancellationError() }
                try self.checkLeaseActive(id: id, lease: lease)
            },
            requestFinish: { [weak self] lease in
                self?.finishLease(id: id, lease: lease)
            }
        )
        leases[id] = lease
        return lease
    }

    func beginTransition() -> SessionEpochTransition {
        beginTransition(ifOpen: nil)!
    }

    func beginTransition(ifOpen expectedEpoch: NetworkSessionEpoch) -> SessionEpochTransition? {
        beginTransition(ifOpen: Optional(expectedEpoch))
    }

    private func beginTransition(ifOpen expectedEpoch: NetworkSessionEpoch?) -> SessionEpochTransition? {
        let cancellations: [@Sendable () -> Void]
        let transition: SessionEpochTransition

        lock.lock()
        switch state {
        case .open(let epoch):
            if let expectedEpoch, epoch != expectedEpoch {
                lock.unlock()
                return nil
            }
            transition = SessionEpochTransition(
                epoch: NetworkSessionEpoch(rawValue: epoch.rawValue + 1),
                id: UUID()
            )
            state = .transitioning(transition)
            afterClosingAdmissionBeforeRetiringLeasesForTesting()
            cancellations = leases.values.compactMap { $0.markRetired() }
            leases.removeAll()
        case .transitioning(let currentTransition):
            transition = currentTransition
            cancellations = []
        case .closed:
            lock.unlock()
            return nil
        }
        lock.unlock()

        if !cancellations.isEmpty {
            beforeInvokingRetiredLeaseCancellationsForTesting()
        }
        cancellations.forEach { $0() }
        return transition
    }

    func open(_ transition: SessionEpochTransition) -> Bool {
        lock.lock()
        defer { lock.unlock() }

        guard case .transitioning(let currentTransition) = state,
              currentTransition == transition else {
            return false
        }

        state = .open(transition.epoch)
        return true
    }

    func close() {
        let cancellations: [@Sendable () -> Void] = lock.withLock {
            if case .closed = state {
                return []
            }
            state = .closed
            afterClosingAdmissionBeforeRetiringLeasesForTesting()
            let cancellations = leases.values.compactMap { $0.markRetired() }
            leases.removeAll()
            return cancellations
        }
        if !cancellations.isEmpty {
            beforeInvokingRetiredLeaseCancellationsForTesting()
        }
        cancellations.forEach { $0() }
    }

    var activeLeaseCountForTesting: Int {
        lock.withLock { leases.count }
    }

    func isOpen(epoch: NetworkSessionEpoch) -> Bool {
        lock.withLock {
            guard case .open(let currentEpoch) = state else {
                return false
            }
            return currentEpoch == epoch
        }
    }

    private func withLockAfterContention<Result>(
        _ afterContention: () -> Void,
        perform operation: () throws -> Result
    ) rethrows -> Result {
        if lock.try() {
            defer { lock.unlock() }
            return try operation()
        }
        afterContention()
        return try lock.withLock(operation)
    }

    private func checkLeaseActive(id: UUID, lease: SessionEpochLease) throws {
        try withLockAfterContention(afterContendedLeaseCheckForTesting) {
            guard case .open(let epoch) = state,
                  epoch == lease.epoch,
                  leases[id] === lease,
                  lease.isActiveUnderControllerLock else {
                throw CancellationError()
            }
        }
    }

    private func finishLease(id: UUID, lease: SessionEpochLease) {
        withLockAfterContention(afterContendedLeaseFinishForTesting) {
            guard leases[id] === lease, lease.markFinished() else { return }
            leases.removeValue(forKey: id)
        }
    }
}

private final class SessionEpochLease: NetworkRequestEpochLease, @unchecked Sendable {
    private enum State {
        case active(cancellation: (@Sendable () -> Void)?)
        case retired(cancellation: (@Sendable () -> Void)?)
        case finished
    }

    let epoch: NetworkSessionEpoch

    private let lock = NSLock()
    private let requestCheckActive: @Sendable (SessionEpochLease) throws -> Void
    private let requestFinish: @Sendable (SessionEpochLease) -> Void
    private var state: State

    init(
        epoch: NetworkSessionEpoch,
        requestCheckActive: @escaping @Sendable (SessionEpochLease) throws -> Void,
        requestFinish: @escaping @Sendable (SessionEpochLease) -> Void
    ) {
        self.epoch = epoch
        self.requestCheckActive = requestCheckActive
        self.requestFinish = requestFinish
        state = .active(cancellation: nil)
    }

    func checkActive() throws {
        do {
            try requestCheckActive(self)
        } catch {
            publishRetirementIfNeeded()
            throw error
        }
    }

    var isActiveUnderControllerLock: Bool {
        lock.withLock {
            if case .active = state {
                return true
            }
            return false
        }
    }

    func installCancellation(_ action: @escaping @Sendable () -> Void) {
        let cancelImmediately = lock.withLock {
            switch state {
            case .active:
                state = .active(cancellation: action)
                return false
            case .retired:
                return true
            case .finished:
                return false
            }
        }
        if cancelImmediately {
            action()
        }
    }

    func finish() {
        requestFinish(self)
        publishRetirementIfNeeded()
    }

    private func publishRetirementIfNeeded() {
        let cancellation: (@Sendable () -> Void)? = lock.withLock {
            guard case .retired(let cancellation) = state else { return nil }
            return cancellation
        }
        cancellation?()
    }

    func markFinished() -> Bool {
        lock.withLock {
            guard case .active = state else { return false }
            state = .finished
            return true
        }
    }

    func markRetired() -> (@Sendable () -> Void)? {
        lock.withLock {
            guard case .active(let cancellation) = state else { return nil }
            state = .retired(cancellation: cancellation)
            return cancellation
        }
    }
}
