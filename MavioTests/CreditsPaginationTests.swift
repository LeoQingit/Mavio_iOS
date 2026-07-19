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
    func testPaginatedScrollViewHostsWithOnlyItsPaginationSurface() {
        let view = PaginatedScrollView(
            canLoadMore: true,
            isLoadingMore: false,
            onLoadMore: {}
        ) {
            Color.clear.frame(height: 1_000)
        }

        XCTAssertNotNil(UIHostingController(rootView: view).view)
    }

    func testPaginationSourceWiresOnlySpinnerAndNoRetryOrErrorFooter() throws {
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
        XCTAssertFalse(source.contains("Retry"))
        XCTAssertFalse(source.contains("Unable to load"))
    }
}
