import Photos
import PhotosUI
import SwiftUI

struct VideoPickerView: View {
    enum Metrics {
        static let navigationHeight: CGFloat = 54
        static let backButtonSize: CGFloat = 44
        static let backIconSize: CGFloat = 20
        static let backVisualLeading: CGFloat = 24
    }

    let coordinator: AnalysisSessionCoordinator
    let flow: HomeAnalysisFlow

    @State private var selectedItem: PhotosPickerItem?
    @State private var isPickerPresented = false
    @State private var importer = PhotoVideoImporter()
    @State private var errorMessage: String?

    var body: some View {
        ZStack {
            MavioUI.Colors.background.ignoresSafeArea()

            VStack(spacing: 0) {
                navigationBar
                Spacer()
            }

            if importer.isImporting {
                importProgress
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .photosPicker(
            isPresented: $isPickerPresented,
            selection: $selectedItem,
            matching: .videos,
            preferredItemEncoding: .current,
            photoLibrary: .shared()
        )
        .photosPickerStyle(.inline)
        .task {
            _ = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
            isPickerPresented = true
        }
        .onChange(of: selectedItem) { _, item in
            guard let item else { return }
            Task { await importSelection(item) }
        }
        .onChange(of: isPickerPresented) { _, isPresented in
            if !isPresented && selectedItem == nil && !importer.isImporting && errorMessage == nil {
                flow.showHome()
            }
        }
        .alert("Unable to Import Video", isPresented: errorBinding) {
            Button("Try Again") {
                selectedItem = nil
                errorMessage = nil
                isPickerPresented = true
            }
            Button("Cancel", role: .cancel) {
                errorMessage = nil
                flow.showHome()
            }
        } message: {
            Text(errorMessage ?? "Please choose another video.")
        }
    }

    private var navigationBar: some View {
        ZStack {
            Text("Choose a video")
                .font(MavioUI.Typography.inter(20))
                .foregroundStyle(MavioUI.Colors.textPrimary)

            HStack {
                Button {
                    importer.cancel()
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

    private var importProgress: some View {
        VStack(spacing: 18) {
            ProgressView(value: importer.fractionCompleted)
                .tint(MavioUI.Colors.primary)
                .frame(width: 210)

            Text("\(Int((importer.fractionCompleted * 100).rounded()))%")
                .font(MavioUI.Typography.sansation(24, weight: .bold))
                .foregroundStyle(MavioUI.Colors.textPrimary)

            Button("Cancel") {
                importer.cancel()
            }
            .font(MavioUI.Typography.inter(14))
            .foregroundStyle(MavioUI.Colors.textSecondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black.opacity(0.6))
    }

    private var errorBinding: Binding<Bool> {
        Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )
    }

    private func importSelection(_ item: PhotosPickerItem) async {
        do {
            let url = try await importer.importVideo(from: item)
            let id = try await coordinator.createSession(
                from: url,
                captureDate: captureDate(for: item)
            )
            flow.showAnalysis(id)
            coordinator.startAnalysis(sessionID: id)
        } catch is CancellationError {
            selectedItem = nil
            isPickerPresented = true
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func captureDate(for item: PhotosPickerItem) -> Date? {
        guard let identifier = item.itemIdentifier else { return nil }
        return PHAsset.fetchAssets(withLocalIdentifiers: [identifier], options: nil)
            .firstObject?
            .creationDate
    }
}
