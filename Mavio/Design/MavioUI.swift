import SwiftUI

enum MavioUI {
    enum Assets {
        static let loginRegistrationBackground = "login_registration_background"
        static let logo = "mavio_logo"
    }

    enum Colors {
        static let primaryHex: UInt32 = 0xCBFF3D
        static let backgroundHex: UInt32 = 0x0C0C10
        static let inputFillHex: UInt32 = 0x14141A
        static let textPrimaryHex: UInt32 = 0xFFFFFF
        static let textSecondaryHex: UInt32 = 0x727285
        static let buttonTextHex: UInt32 = 0x1D1D1D
        static let cardBackgroundHex: UInt32 = 0x15171D
        static let dataHex: UInt32 = 0x627548

        static let inputStrokeOpacity = 0.05

        static let primary = Color(hex: primaryHex)
        static let background = Color(hex: backgroundHex)
        static let inputFill = Color(hex: inputFillHex)
        static let inputStroke = Color(hex: textPrimaryHex, opacity: inputStrokeOpacity)
        static let textPrimary = Color(hex: textPrimaryHex)
        static let textSecondary = Color(hex: textSecondaryHex)
        static let buttonText = Color(hex: buttonTextHex)
        static let cardBackground = Color(hex: cardBackgroundHex)
        static let data = Color(hex: dataHex)
    }

    enum Typography {
        enum FontName {
            static let inter = "Inter"
            static let sansation = "Sansation"
        }

        enum Size {
            static let display: CGFloat = 26
            static let title: CGFloat = 24
            static let body: CGFloat = 16
            static let callout: CGFloat = 15
            static let subheadline: CGFloat = 14
            static let footnote: CGFloat = 13
            static let caption: CGFloat = 12
            static let captionSmall: CGFloat = 11
        }

        static func inter(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
            Font.custom(FontName.inter, size: size).weight(weight)
        }

        static func sansation(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
            Font.custom(FontName.sansation, size: size).weight(weight)
        }
    }
}

private extension Color {
    init(hex: UInt32, opacity: Double = 1.0) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255.0,
            green: Double((hex >> 8) & 0xFF) / 255.0,
            blue: Double(hex & 0xFF) / 255.0,
            opacity: opacity
        )
    }
}
