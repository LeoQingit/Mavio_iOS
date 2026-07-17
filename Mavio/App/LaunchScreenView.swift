import SwiftUI

struct LaunchScreenView: View {
    enum Metrics {
        static let logoSize = CGSize(width: 154, height: 112)
        static let logoCenterYOffset: CGFloat = -40

        static func logoCenter(in screenSize: CGSize) -> CGPoint {
            CGPoint(
                x: screenSize.width / 2,
                y: screenSize.height / 2 + logoCenterYOffset
            )
        }
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                Color.black.ignoresSafeArea()

                Image(MavioUI.Assets.loginRegistrationBackground)
                    .resizable()
                    .scaledToFill()
                    .frame(width: geometry.size.width, height: geometry.size.height)
                    .clipped()
                    .ignoresSafeArea()

                Image(MavioUI.Assets.launchVolosophyLogo)
                    .resizable()
                    .scaledToFit()
                    .frame(width: Metrics.logoSize.width, height: Metrics.logoSize.height)
                    .position(Metrics.logoCenter(in: geometry.size))
            }
        }
        .ignoresSafeArea()
        .preferredColorScheme(.dark)
    }
}
