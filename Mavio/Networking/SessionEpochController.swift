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
    private var state = AdmissionState.open(NetworkSessionEpoch(rawValue: 0))
    private var leases: [UUID: SessionEpochLease] = [:]

    func acquireNetworkRequestEpochLease() throws -> any NetworkRequestEpochLease {
        lock.lock()
        defer { lock.unlock() }

        guard case .open(let epoch) = state else {
            throw CancellationError()
        }

        let id = UUID()
        let lease = SessionEpochLease(epoch: epoch) { [weak self] in
            self?.removeLease(id: id)
        }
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
        let retiredLeases: [SessionEpochLease]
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
            retiredLeases = Array(leases.values)
            leases.removeAll()
        case .transitioning(let currentTransition):
            transition = currentTransition
            retiredLeases = []
        case .closed:
            lock.unlock()
            return nil
        }
        lock.unlock()

        retiredLeases.forEach { $0.retire() }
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
        let retiredLeases: [SessionEpochLease] = lock.withLock {
            if case .closed = state {
                return []
            }
            state = .closed
            let retiredLeases = Array(leases.values)
            leases.removeAll()
            return retiredLeases
        }
        retiredLeases.forEach { $0.retire() }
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

    private func removeLease(id: UUID) {
        lock.withLock {
            _ = leases.removeValue(forKey: id)
        }
    }
}

private final class SessionEpochLease: NetworkRequestEpochLease, @unchecked Sendable {
    private enum State {
        case active(
            cancellation: (@Sendable () -> Void)?,
            finish: (@Sendable () -> Void)?
        )
        case retired
        case finished
    }

    let epoch: NetworkSessionEpoch

    private let lock = NSLock()
    private var state: State

    init(
        epoch: NetworkSessionEpoch,
        finish: @escaping @Sendable () -> Void
    ) {
        self.epoch = epoch
        state = .active(cancellation: nil, finish: finish)
    }

    func checkActive() throws {
        let isActive = lock.withLock {
            if case .active = state {
                return true
            }
            return false
        }
        if !isActive {
            throw CancellationError()
        }
    }

    func installCancellation(_ action: @escaping @Sendable () -> Void) {
        let cancelImmediately = lock.withLock {
            switch state {
            case .active(_, let finish):
                state = .active(cancellation: action, finish: finish)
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
        let finish: (@Sendable () -> Void)? = lock.withLock {
            guard case .active(_, let finish) = state else {
                return nil
            }
            state = .finished
            return finish
        }
        finish?()
    }

    func retire() {
        let cancellation: (@Sendable () -> Void)? = lock.withLock {
            guard case .active(let cancellation, _) = state else {
                return nil
            }
            state = .retired
            return cancellation
        }
        cancellation?()
    }
}
