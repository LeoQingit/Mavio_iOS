import AVFoundation
import SwiftUI
import UIKit

struct CameraView: View {
    let model: CameraViewModel
    let handlesScenePhase: Bool
    let onOutput: (CameraNavigationOutput) -> Void

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.recordingGuideViewportOverride) private var viewportOverride

    init(
        model: CameraViewModel,
        handlesScenePhase: Bool = true,
        onOutput: @escaping (CameraNavigationOutput) -> Void = { _ in }
    ) {
        self.model = model
        self.handlesScenePhase = handlesScenePhase
        self.onOutput = onOutput
    }

    var body: some View {
        GeometryReader { geometry in
            let viewport = cameraViewport(geometry: geometry)
            let render = CameraLayout.renderModel(in: viewport, visualState: model.visualState)

            ZStack {
                Color.camera(hex: render.backgroundHex)
                    .ignoresSafeArea()

                preview
                    .frame(width: render.previewFrame.width, height: render.previewFrame.height)
                    .opacity(render.visualState.previewOpacity)

                if render.visualState.guidanceOpacity > 0 {
                    guidance(render)
                        .opacity(render.visualState.guidanceOpacity)
                        .transition(.opacity)
                }

                if render.visualState.showsInitializationSpinner {
                    AnalysisSessionSpinner()
                        .frame(
                            width: render.spinnerSize,
                            height: render.spinnerSize
                        )
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("Initializing camera")
                        .accessibilityIdentifier(
                            CameraAccessibilityIdentifier.initializationSpinner
                        )
                }

                if render.visualState.showsClose {
                    closeButton(render)
                }

                if render.visualState.recordControl != .hidden {
                    recordButton(render)
                }
            }
            .frame(width: render.viewportFrame.width, height: render.viewportFrame.height)
            .clipped()
        }
        .ignoresSafeArea()
        .dynamicTypeSize(.medium)
        .preferredColorScheme(.dark)
        .animation(
            .easeInOut(duration: CameraLayout.transitionDuration),
            value: model.visualState.previewOpacity
        )
        .animation(
            .easeInOut(duration: CameraLayout.transitionDuration),
            value: model.visualState.guidanceOpacity
        )
        .animation(
            .easeInOut(duration: CameraLayout.transitionDuration),
            value: model.visualState.recordControl
        )
        .onAppear {
            model.enter()
            deliverOutputIfAvailable()
        }
        .onChange(of: scenePhase) { _, phase in
            guard handlesScenePhase else { return }
            if phase == .background {
                model.sceneDidEnterBackground()
            } else if phase == .active {
                model.sceneDidBecomeActive()
            }
        }
        .onReceive(
            NotificationCenter.default.publisher(
                for: UIApplication.protectedDataWillBecomeUnavailableNotification
            )
        ) { _ in
            model.deviceDidLock()
        }
        .onChange(of: model.state) { _, _ in
            deliverOutputIfAvailable()
        }
        .onChange(of: model.hasConsumableOutput) { _, _ in
            deliverOutputIfAvailable()
        }
        .onDisappear {
            model.hostDidDisappear()
        }
    }

    @ViewBuilder
    private var preview: some View {
        if let session = model.previewSession {
            CameraPreviewRepresentable(
                session: session,
                orientation: model.previewOrientation,
                isVisible: model.showsPreview
            )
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

    private func guidance(_ render: CameraRenderModel) -> some View {
        ZStack {
            Color.camera(hex: render.entryMaskHex, opacity: render.entryMaskOpacity)
                .ignoresSafeArea()

            RoundedRectangle(cornerRadius: render.alignmentCornerRadius)
                .fill(
                    Color.camera(
                        hex: render.alignmentHex,
                        opacity: render.alignmentFillOpacity
                    )
                )
                .overlay {
                    RoundedRectangle(cornerRadius: render.alignmentCornerRadius)
                        .stroke(
                            Color.camera(hex: render.alignmentHex),
                            lineWidth: render.alignmentStrokeWidth
                        )
                }
                .frame(width: render.alignmentFrame.width, height: render.alignmentFrame.height)
                .position(x: render.alignmentFrame.midX, y: render.alignmentFrame.midY)

            Text(render.caption)
                .font(
                    Font.custom(
                        MavioUI.Typography.FontName.interSemiBold,
                        fixedSize: render.captionFontSize
                    )
                )
                .foregroundStyle(.white)
                .lineLimit(CameraLayout.captionMaximumLines)
                .multilineTextAlignment(.center)
                .frame(width: render.captionFrame.width, height: render.captionFrame.height)
                .position(x: render.captionFrame.midX, y: render.captionFrame.midY)
                .accessibilityIdentifier(CameraAccessibilityIdentifier.caption)
        }
        .allowsHitTesting(false)
    }

    private func closeButton(_ render: CameraRenderModel) -> some View {
        return Button {
            model.close()
        } label: {
            Image(MavioUI.Assets.recordingGuideClose)
                .resizable()
                .scaledToFit()
                .frame(width: render.closeIconSize, height: render.closeIconSize)
                .frame(width: render.closeControlSize, height: render.closeControlSize)
                .background {
                    Circle()
                        .fill(
                            Color.camera(
                                hex: render.closeBackgroundHex,
                                opacity: render.closeBackgroundOpacity
                            )
                        )
                }
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .allowsHitTesting(model.controlsEnabled)
        .accessibilityLabel("Close camera")
        .accessibilityIdentifier(CameraAccessibilityIdentifier.close)
        .position(x: render.closeFrame.midX, y: render.closeFrame.midY)
    }

    private func recordButton(_ render: CameraRenderModel) -> some View {
        return Button {
            model.recordButtonTapped()
        } label: {
            ZStack {
                Circle()
                    .stroke(
                        Color.camera(hex: render.recordOuterHex),
                        lineWidth: render.recordOuterStrokeWidth
                    )

                if render.visualState.recordControl == .stoppingSpinner {
                    AnalysisSessionSpinner()
                        .frame(
                            width: render.spinnerSize,
                            height: render.spinnerSize
                        )
                        .transition(.opacity)
                        .accessibilityElement(children: .ignore)
                        .accessibilityIdentifier(CameraAccessibilityIdentifier.stoppingSpinner)
                } else {
                    Circle()
                        .fill(Color.camera(hex: render.recordOuterHex))
                        .frame(
                            width: render.recordIdleDiameter,
                            height: render.recordIdleDiameter
                        )
                        .opacity(render.visualState.recordControl == .idle ? 1 : 0)
                        .scaleEffect(render.visualState.recordControl == .idle ? 1 : 0.6)

                    RoundedRectangle(cornerRadius: render.recordActiveCornerRadius)
                        .fill(Color.camera(hex: render.recordActiveHex))
                        .frame(
                            width: render.recordActiveSize,
                            height: render.recordActiveSize
                        )
                        .opacity(render.visualState.recordControl == .active ? 1 : 0)
                        .scaleEffect(render.visualState.recordControl == .active ? 1 : 0.6)
                }
            }
            .frame(width: render.recordControlSize, height: render.recordControlSize)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .allowsHitTesting(model.recordControlIsEnabled)
        .accessibilityLabel(model.recordControlIsActive ? "Stop recording" : "Start recording")
        .accessibilityIdentifier(CameraAccessibilityIdentifier.record)
        .position(x: render.recordFrame.midX, y: render.recordFrame.midY)
    }

    private func deliverOutputIfAvailable() {
        guard let output = model.consumeOutputOnce() else { return }
        onOutput(output)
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
                ),
                landscapeOrientation: viewportOverride.landscapeOrientation
            )
        }
        return CameraViewport(
            size: geometry.size,
            safeArea: CameraSafeArea(
                top: geometry.safeAreaInsets.top,
                leading: geometry.safeAreaInsets.leading,
                bottom: geometry.safeAreaInsets.bottom,
                trailing: geometry.safeAreaInsets.trailing
            ),
            landscapeOrientation: .landscapeRight
        )
    }
}

private struct CameraPreviewRepresentable: UIViewRepresentable {
    let session: AVCaptureSession
    let orientation: RecordingLandscapeOrientation
    let isVisible: Bool

    func makeUIView(context: Context) -> CameraPreviewView {
        let view = CameraPreviewView(session: session)
        if isVisible {
            view.updateOrientation(orientation)
        }
        return view
    }

    func updateUIView(_ view: CameraPreviewView, context: Context) {
        guard isVisible else { return }
        view.updateOrientation(orientation)
    }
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
