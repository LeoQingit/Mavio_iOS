import AVFoundation
import UIKit

final class CameraPreviewView: UIView {
    static func rotationAngle(for orientation: RecordingLandscapeOrientation) -> CGFloat {
        orientation == .landscapeLeft ? 180 : 0
    }

    override class var layerClass: AnyClass {
        AVCaptureVideoPreviewLayer.self
    }

    private var previewLayer: AVCaptureVideoPreviewLayer {
        layer as! AVCaptureVideoPreviewLayer
    }

    init(session: AVCaptureSession) {
        super.init(frame: .zero)
        previewLayer.session = session
        previewLayer.videoGravity = .resizeAspectFill
    }

    func updateOrientation(_ orientation: RecordingLandscapeOrientation) {
        let angle = Self.rotationAngle(for: orientation)
        guard let connection = previewLayer.connection,
              connection.isVideoRotationAngleSupported(angle) else {
            return
        }
        connection.videoRotationAngle = angle
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is unavailable")
    }
}
