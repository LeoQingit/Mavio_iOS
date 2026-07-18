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
