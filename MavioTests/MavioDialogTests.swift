import CoreGraphics
import XCTest
@testable import Mavio

@MainActor
final class MavioDialogTests: XCTestCase {
    func testDialogLayoutMatchesApprovedGeometryAndMotion() {
        XCTAssertEqual(MavioDialogLayout.cardSize, CGSize(width: 283, height: 226))
        XCTAssertEqual(MavioDialogLayout.cardCornerRadius, 24)
        XCTAssertEqual(MavioDialogLayout.cardBorderWidth, 1)
        XCTAssertEqual(MavioDialogLayout.contentInset, 24)
        XCTAssertEqual(MavioDialogLayout.primaryButtonSize, CGSize(width: 235, height: 52))
        XCTAssertEqual(MavioDialogLayout.primaryButtonCornerRadius, 26)
        XCTAssertEqual(MavioDialogLayout.backgroundBlurRadius, 8)
        XCTAssertEqual(MavioDialogLayout.maximumBackdropOpacity, 0.6)
        XCTAssertEqual(MavioDialogLayout.initialScale, 0.96)
        XCTAssertEqual(MavioDialogLayout.animationDuration, 0.2)
    }

    func testDialogCarriesCallerProvidedCopyAndSecondaryAction() {
        let dialog = MavioDialogView(
            title: "Photos Access Required",
            message: "Allow photo library access in Settings to save clips.",
            primaryTitle: "Open Settings",
            onPrimary: {},
            secondaryTitle: "Cancel",
            onSecondary: {}
        )

        XCTAssertEqual(dialog.title, "Photos Access Required")
        XCTAssertEqual(dialog.message, "Allow photo library access in Settings to save clips.")
        XCTAssertEqual(dialog.primaryTitle, "Open Settings")
        XCTAssertEqual(dialog.secondaryTitle, "Cancel")
        XCTAssertNotNil(dialog.onSecondary)
    }

    func testDialogOmitsSecondaryWhenNotProvided() {
        let dialog = MavioDialogView(
            title: "Unable to Play Video",
            message: "The original video is unavailable.",
            primaryTitle: "OK",
            onPrimary: {}
        )

        XCTAssertNil(dialog.secondaryTitle)
        XCTAssertNil(dialog.onSecondary)
    }
}
