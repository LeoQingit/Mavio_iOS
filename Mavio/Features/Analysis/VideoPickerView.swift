import SwiftUI
import UIKit

@MainActor
private final class VideoPickerModelOwner: ObservableObject {
    let model: AlbumPickerModel

    init(factory: @MainActor () -> AlbumPickerModel) {
        model = factory()
    }
}

struct VideoPickerView: View {
    enum Metrics {
        static let navigationHeight: CGFloat = 54
        static let backButtonSize: CGFloat = 44
        static let backIconSize: CGFloat = 20
        static let backVisualLeading: CGFloat = 24
        static let columnCount = 3
        static let selectionSize: CGFloat = 24
        static let selectionInset: CGFloat = 6
        static let cloudSize: CGFloat = 24
        static let cloudInset: CGFloat = 4
        static let durationHeight: CGFloat = 18
        static let durationHorizontalPadding: CGFloat = 6
        static let durationInset: CGFloat = 6
        static let actionHorizontalMargin: CGFloat = 32
        static let actionHeight: CGFloat = 56
        static let actionBottomGap: CGFloat = 10
        static let actionCornerRadius: CGFloat = 30

        static func actionBottomPadding(safeAreaInset _: CGFloat) -> CGFloat {
            actionBottomGap
        }

        static func gridBottomClearance(safeAreaInset: CGFloat) -> CGFloat {
            actionHeight + actionBottomPadding(safeAreaInset: safeAreaInset) + actionBottomGap
        }
    }

    let coordinator: AnalysisSessionCoordinator
    let flow: HomeAnalysisFlow

    @Environment(\.displayScale) private var displayScale
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var modelOwner: VideoPickerModelOwner

    private var model: AlbumPickerModel {
        modelOwner.model
    }

    init(
        coordinator: AnalysisSessionCoordinator,
        flow: HomeAnalysisFlow,
        modelFactory: @escaping @MainActor () -> AlbumPickerModel = {
            let service = PhotoLibraryVideoService()
            let thumbnailLoader = AlbumThumbnailLoader()
            return AlbumPickerModel(
                service: service,
                thumbnailLoader: thumbnailLoader
            )
        }
    ) {
        self.coordinator = coordinator
        self.flow = flow
        _modelOwner = StateObject(wrappedValue: VideoPickerModelOwner(
            factory: modelFactory
        ))
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .bottom) {
                MavioUI.Colors.background.ignoresSafeArea()

                VStack(spacing: 0) {
                    navigationBar
                    videoGrid(in: geometry)
                }

                uploadLayer(safeAreaInset: geometry.safeAreaInsets.bottom)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .task {
            await model.loadForAlbumPresentation()
        }
        .onReceive(NotificationCenter.default.publisher(
            for: UIApplication.didReceiveMemoryWarningNotification
        )) { _ in
            Task { @MainActor in
                await model.handleMemoryWarning()
            }
        }
        .onDisappear {
            let teardown = model.beginAlbumTeardown()
            Task { @MainActor in
                await model.finishAlbumTeardown(teardown)
            }
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            Task { @MainActor in
                if await model.handleSettingsReturn() == .home {
                    flow.showHome()
                }
            }
        }
        .overlay {
            if model.showsPermissionAlert {
                MavioDialogView(
                    title: "Photos Access Required",
                    message: "Allow photo library access in Settings to choose videos.",
                    primaryTitle: "Open Settings",
                    onPrimary: {
                        model.openSettings()
                        UIApplication.shared.open(URL(string: UIApplication.openSettingsURLString)!)
                    },
                    secondaryTitle: "Cancel",
                    onSecondary: {
                        _ = model.cancelPermissionAlert()
                        flow.showHome()
                    }
                )
            }
        }
    }

    private var navigationBar: some View {
        ZStack {
            Text("Album")
                .font(MavioUI.Typography.inter(20))
                .foregroundStyle(MavioUI.Colors.textPrimary)

            HStack {
                Button {
                    flow.showHome()
                } label: {
                    Image(MavioUI.Assets.iconNavBackNavigation)
                        .resizable()
                        .scaledToFit()
                        .frame(width: Metrics.backIconSize, height: Metrics.backIconSize)
                        .frame(width: Metrics.backButtonSize, height: Metrics.backButtonSize)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.leading, Metrics.backVisualLeading - (Metrics.backButtonSize - Metrics.backIconSize) / 2)

                Spacer()
            }
        }
        .frame(height: Metrics.navigationHeight)
    }

    private func videoGrid(in geometry: GeometryProxy) -> some View {
        let side = geometry.size.width / CGFloat(Metrics.columnCount)
        let metrics = AlbumGridMetrics(
            cellPointSide: side,
            viewportHeight: max(0, geometry.size.height - Metrics.navigationHeight),
            columnCount: Metrics.columnCount,
            displayScale: displayScale
        )

        return ScrollView(showsIndicators: false) {
            LazyVGrid(
                columns: Array(
                    repeating: GridItem(.flexible(), spacing: 0),
                    count: Metrics.columnCount
                ),
                spacing: 0
            ) {
                ForEach(model.videos) { video in
                    AlbumVideoCell(
                        video: video,
                        side: side,
                        targetPixelSize: model.targetPixelSize,
                        isSelected: model.selectedID == video.id,
                        service: model.service,
                        thumbnailLoader: model.thumbnailLoader,
                        onSelect: { model.select(video) },
                        onMount: { token, identifier in
                            model.cellDidAppear(token: token, identifier: identifier)
                        },
                        onUnmount: { token in
                            model.cellDidDisappear(token: token)
                        }
                    )
                }
            }
            .padding(.bottom, Metrics.gridBottomClearance(safeAreaInset: geometry.safeAreaInsets.bottom))
        }
        .task(id: metrics) {
            model.updateGridMetrics(metrics)
        }
    }

    @ViewBuilder
    private func uploadLayer(safeAreaInset: CGFloat) -> some View {
        ZStack {
            if model.selectedVideo != nil {
                uploadButton
                    .padding(.horizontal, Metrics.actionHorizontalMargin)
                    .padding(
                        .bottom,
                        Metrics.actionBottomPadding(safeAreaInset: safeAreaInset)
                    )
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.20), value: model.selectedVideo != nil)
    }

    private var uploadButton: some View {
        Button {
            Task { @MainActor in
                guard let id = await model.submit({ video, thumbnailData in
                    try await coordinator.createProvisionalSession(asset: video, thumbnailData: thumbnailData)
                }) else {
                    return
                }
                flow.showAnalysis(id)
                coordinator.enterSession(id)
            }
        } label: {
            Text("Upload a video")
                .font(MavioUI.Typography.inter(15, weight: .semibold))
                .foregroundStyle(MavioUI.Colors.buttonText)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .frame(height: Metrics.actionHeight)
        .background(MavioUI.Colors.primary)
        .clipShape(RoundedRectangle(cornerRadius: Metrics.actionCornerRadius))
        .shadow(color: MavioUI.Colors.primary.opacity(0.14), radius: 32, y: 10)
    }

}
