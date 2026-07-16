import AVFoundation
import SwiftUI
import UIKit

struct CameraView: View {
    let model: CameraViewModel
    let onOutput: (CameraNavigationOutput) -> Void

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.recordingGuideViewportOverride) private var viewportOverride

    init(
        model: CameraViewModel,
        onOutput: @escaping (CameraNavigationOutput) -> Void = { _ in }
    ) {
        self.model = model
        self.onOutput = onOutput
    }

    var body: some View {
        GeometryReader { geometry in
            let viewport = cameraViewport(geometry: geometry)

            ZStack {
                Color.camera(hex: CameraLayout.backgroundHex)
                    .ignoresSafeArea()

                preview
                    .opacity(model.showsPreview ? 1 : 0)

                if model.showsGuidance {
                    guidance(in: viewport)
                        .transition(.opacity)
                }

                if model.state == .initializing {
                    AnalysisSessionSpinner()
                        .frame(
                            width: CameraLayout.spinnerSize,
                            height: CameraLayout.spinnerSize
                        )
                }

                if model.showsClose {
                    closeButton(in: viewport)
                }

                if model.showsRecordControl {
                    recordButton(in: viewport)
                }
            }
            .frame(width: viewport.size.width, height: viewport.size.height)
            .clipped()
        }
        .ignoresSafeArea()
        .dynamicTypeSize(.medium)
        .preferredColorScheme(.dark)
        .animation(
            .easeInOut(duration: CameraLayout.contentTransitionDuration),
            value: model.state == .initializing
        )
        .animation(
            .easeInOut(duration: CameraLayout.guidanceFadeDuration),
            value: model.showsGuidance
        )
        .animation(
            .easeInOut(duration: CameraLayout.recordMorphDuration),
            value: model.recordControlIsActive
        )
        .task {
            model.enter()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background {
                model.sceneDidEnterBackground()
            }
        }
        .onReceive(
            NotificationCenter.default.publisher(
                for: UIApplication.protectedDataWillBecomeUnavailableNotification
            )
        ) { _ in
            model.deviceDidLock()
        }
        .onChange(of: model.state) { _, state in
            guard state == .terminal, let output = model.output else { return }
            onOutput(output)
        }
    }

    @ViewBuilder
    private var preview: some View {
        if let session = model.previewSession {
            CameraPreviewRepresentable(session: session)
                .contentShape(Rectangle())
                .gesture(
                    MagnifyGesture()
                        .onChanged { value in
                            model.beginPinch()
                            model.updatePinch(scale: value.magnification)
                        }
                        .onEnded { _ in
                            model.endPinch()
                        }
                )
                .ignoresSafeArea()
        } else {
            Color.black
                .ignoresSafeArea()
        }
    }

    private func guidance(in viewport: CameraViewport) -> some View {
        ZStack {
            Color.camera(hex: CameraLayout.entryMaskHex, opacity: CameraLayout.entryMaskOpacity)
                .ignoresSafeArea()

            let alignmentFrame = CameraLayout.alignmentFrame(in: viewport)
            RoundedRectangle(cornerRadius: CameraLayout.alignmentCornerRadius)
                .fill(
                    Color.camera(
                        hex: CameraLayout.alignmentHex,
                        opacity: CameraLayout.alignmentFillOpacity
                    )
                )
                .overlay {
                    RoundedRectangle(cornerRadius: CameraLayout.alignmentCornerRadius)
                        .stroke(
                            Color.camera(hex: CameraLayout.alignmentHex),
                            lineWidth: CameraLayout.alignmentStrokeWidth
                        )
                }
                .frame(width: alignmentFrame.width, height: alignmentFrame.height)
                .position(x: alignmentFrame.midX, y: alignmentFrame.midY)

            let captionFrame = CameraLayout.captionFrame(in: viewport)
            Text(CameraLayout.caption)
                .font(
                    Font.custom(
                        MavioUI.Typography.FontName.interSemiBold,
                        fixedSize: CameraLayout.captionFontSize
                    )
                )
                .foregroundStyle(.white)
                .lineLimit(CameraLayout.captionMaximumLines)
                .multilineTextAlignment(.center)
                .frame(width: captionFrame.width, height: captionFrame.height)
                .position(x: captionFrame.midX, y: captionFrame.midY)
        }
        .allowsHitTesting(false)
    }

    private func closeButton(in viewport: CameraViewport) -> some View {
        let frame = CameraLayout.closeControlFrame(in: viewport)
        return Button {
            model.close()
        } label: {
            Image(MavioUI.Assets.recordingGuideClose)
                .resizable()
                .scaledToFit()
                .frame(width: CameraLayout.closeIconSize, height: CameraLayout.closeIconSize)
                .frame(width: CameraLayout.closeControlSize, height: CameraLayout.closeControlSize)
                .background {
                    Circle()
                        .fill(
                            Color.camera(
                                hex: CameraLayout.closeBackgroundHex,
                                opacity: CameraLayout.closeBackgroundOpacity
                            )
                        )
                }
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(!model.controlsEnabled)
        .accessibilityLabel("Close camera")
        .position(x: frame.midX, y: frame.midY)
    }

    private func recordButton(in viewport: CameraViewport) -> some View {
        let frame = CameraLayout.recordControlFrame(in: viewport)
        return Button {
            model.recordButtonTapped()
        } label: {
            ZStack {
                Circle()
                    .stroke(
                        Color.camera(hex: CameraLayout.recordOuterHex),
                        lineWidth: CameraLayout.recordOuterStrokeWidth
                    )

                if model.showsStoppingSpinner {
                    AnalysisSessionSpinner()
                        .frame(
                            width: CameraLayout.spinnerSize,
                            height: CameraLayout.spinnerSize
                        )
                        .transition(.opacity)
                } else {
                    Circle()
                        .fill(Color.camera(hex: CameraLayout.recordOuterHex))
                        .frame(
                            width: CameraLayout.recordIdleDiameter,
                            height: CameraLayout.recordIdleDiameter
                        )
                        .opacity(model.recordControlIsActive ? 0 : 1)
                        .scaleEffect(model.recordControlIsActive ? 0.6 : 1)

                    RoundedRectangle(cornerRadius: CameraLayout.recordActiveCornerRadius)
                        .fill(Color.camera(hex: CameraLayout.recordActiveHex))
                        .frame(
                            width: CameraLayout.recordActiveSize,
                            height: CameraLayout.recordActiveSize
                        )
                        .opacity(model.recordControlIsActive ? 1 : 0)
                        .scaleEffect(model.recordControlIsActive ? 1 : 0.6)
                }
            }
            .frame(width: CameraLayout.recordControlSize, height: CameraLayout.recordControlSize)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(!model.recordControlIsEnabled)
        .accessibilityLabel(model.recordControlIsActive ? "Stop recording" : "Start recording")
        .position(x: frame.midX, y: frame.midY)
    }

    private func cameraViewport(geometry: GeometryProxy) -> CameraViewport {
        if let viewportOverride {
            return CameraViewport(
                size: viewportOverride.size,
                safeArea: CameraSafeArea(
                    top: viewportOverride.safeArea.top,
                    leading: viewportOverride.safeArea.leading,
                    bottom: viewportOverride.safeArea.bottom,
                    trailing: viewportOverride.safeArea.trailing
                )
            )
        }
        return CameraViewport(
            size: geometry.size,
            safeArea: CameraSafeArea(
                top: geometry.safeAreaInsets.top,
                leading: geometry.safeAreaInsets.leading,
                bottom: geometry.safeAreaInsets.bottom,
                trailing: geometry.safeAreaInsets.trailing
            )
        )
    }
}

private struct CameraPreviewRepresentable: UIViewRepresentable {
    let session: AVCaptureSession

    func makeUIView(context: Context) -> CameraPreviewView {
        CameraPreviewView(session: session)
    }

    func updateUIView(_ view: CameraPreviewView, context: Context) {}
}

private extension Color {
    static func camera(hex: UInt32, opacity: Double = 1) -> Color {
        Color(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }
}
