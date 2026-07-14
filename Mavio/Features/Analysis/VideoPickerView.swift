import SwiftUI
import UIKit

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
        static let actionBottomGap: CGFloat = 12
        static let actionCornerRadius: CGFloat = 30

        static func actionBottomPadding(safeAreaInset: CGFloat) -> CGFloat {
            safeAreaInset + actionBottomGap
        }

        static func gridBottomClearance(safeAreaInset: CGFloat) -> CGFloat {
            actionHeight + actionBottomPadding(safeAreaInset: safeAreaInset) + actionBottomGap
        }
    }

    let coordinator: AnalysisSessionCoordinator
    let flow: HomeAnalysisFlow

    @Environment(\.scenePhase) private var scenePhase
    @State private var model = AlbumPickerModel(service: PhotoLibraryVideoService())

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .bottom) {
                MavioUI.Colors.background.ignoresSafeArea()

                VStack(spacing: 0) {
                    navigationBar
                    videoGrid(in: geometry)
                }

                if model.selectedVideo != nil {
                    uploadButton
                        .padding(.horizontal, Metrics.actionHorizontalMargin)
                        .padding(
                            .bottom,
                            Metrics.actionBottomPadding(safeAreaInset: geometry.safeAreaInsets.bottom)
                        )
                        .transition(.opacity)
                }
            }
            .animation(.easeInOut(duration: 0.20), value: model.selectedID)
        }
        .toolbar(.hidden, for: .navigationBar)
        .task {
            await model.load()
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            Task { @MainActor in
                if await model.handleSettingsReturn() == .home {
                    flow.showHome()
                }
            }
        }
        .alert("Photos Access Required", isPresented: permissionBinding) {
            Button("Cancel", role: .cancel) { flow.showHome() }
            Button("Open Settings") {
                model.openSettings()
                UIApplication.shared.open(URL(string: UIApplication.openSettingsURLString)!)
            }
        } message: {
            Text("Allow photo library access in Settings to choose videos.")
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
                    Image(MavioUI.Assets.iconNavBack)
                        .resizable()
                        .scaledToFit()
                        .frame(width: Metrics.backIconSize, height: Metrics.backIconSize)
                        .frame(width: Metrics.backButtonSize, height: Metrics.backButtonSize)
                }
                .buttonStyle(.plain)
                .padding(.leading, Metrics.backVisualLeading - (Metrics.backButtonSize - Metrics.backIconSize) / 2)

                Spacer()
            }
        }
        .frame(height: Metrics.navigationHeight)
    }

    private func videoGrid(in geometry: GeometryProxy) -> some View {
        ScrollView(showsIndicators: false) {
            LazyVGrid(
                columns: Array(
                    repeating: GridItem(.flexible(), spacing: 0),
                    count: Metrics.columnCount
                ),
                spacing: 0
            ) {
                ForEach(model.videos) { video in
                    videoCell(video, side: geometry.size.width / CGFloat(Metrics.columnCount))
                }
            }
            .padding(.bottom, Metrics.gridBottomClearance(safeAreaInset: geometry.safeAreaInsets.bottom))
        }
    }

    private func videoCell(_ video: PhotoLibraryVideo, side: CGFloat) -> some View {
        Button {
            model.select(video)
        } label: {
            ZStack {
                thumbnail(for: video)

                selectionIndicator(isSelected: model.selectedID == video.id)
                    .frame(width: Metrics.selectionSize, height: Metrics.selectionSize)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                    .padding(Metrics.selectionInset)

                if model.availability[video.id]?.showsCloudMarker == true {
                    Image(MavioUI.Assets.iconAlbumCloud)
                        .resizable()
                        .renderingMode(.original)
                        .scaledToFit()
                        .frame(width: Metrics.cloudSize, height: Metrics.cloudSize)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        .padding(Metrics.cloudInset)
                        .transaction { $0.animation = nil }
                }

                Text(AlbumDurationFormatter.string(seconds: video.duration))
                    .font(MavioUI.Typography.inter(11))
                    .foregroundStyle(.white)
                    .frame(height: 14)
                    .padding(.horizontal, Metrics.durationHorizontalPadding)
                    .frame(height: Metrics.durationHeight)
                    .background(Color(red: 18 / 255, green: 18 / 255, blue: 24 / 255).opacity(0.90))
                    .clipShape(Capsule())
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                    .padding(Metrics.durationInset)
            }
            .frame(width: side, height: side)
            .clipped()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func thumbnail(for video: PhotoLibraryVideo) -> some View {
        if let data = model.thumbnails[video.id], let image = UIImage(data: data) {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
        } else {
            Color.black
        }
    }

    private func selectionIndicator(isSelected: Bool) -> some View {
        ZStack {
            Circle()
                .stroke(.white, lineWidth: 1)
                .opacity(isSelected ? 0 : 1)

            Image(MavioUI.Assets.iconAlbumSelected)
                .resizable()
                .renderingMode(.original)
                .scaledToFit()
                .opacity(isSelected ? 1 : 0)
        }
        .animation(.easeInOut(duration: 0.20), value: isSelected)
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
        }
        .buttonStyle(.plain)
        .frame(height: Metrics.actionHeight)
        .background(MavioUI.Colors.primary)
        .clipShape(RoundedRectangle(cornerRadius: Metrics.actionCornerRadius))
        .shadow(color: MavioUI.Colors.primary.opacity(0.14), radius: 32, y: 10)
    }

    private var permissionBinding: Binding<Bool> {
        Binding(
            get: { model.showsPermissionAlert },
            set: { isPresented in
                if !isPresented {
                    _ = model.cancelPermissionAlert()
                }
            }
        )
    }
}
