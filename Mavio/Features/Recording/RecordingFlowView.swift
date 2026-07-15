import SwiftUI

struct RecordingFlowView: View {
    let flow: RecordingFlow

    var body: some View {
        ZStack {
            Color(red: 12 / 255, green: 12 / 255, blue: 16 / 255)

            if flow.isContentVisible {
                routeContent
                    .id(String(describing: flow.route))
                    .transition(.opacity)
            }
        }
        .ignoresSafeArea()
        .preferredColorScheme(.dark)
        .animation(.easeInOut(duration: 0.2), value: flow.isContentVisible)
        .animation(
            flow.isPageTransitioning ? nil : .easeInOut(duration: 0.2),
            value: flow.route
        )
    }

    @ViewBuilder
    private var routeContent: some View {
        switch flow.route {
        case let .guide(page):
            guideShell(page)
        case .camera(.initializing):
            ProgressView()
                .tint(.white)
        case .camera:
            Color.clear
        case .checking, .permissionAlert, .openingSettings, .awaitingSettings, .exiting, nil:
            EmptyView()
        }
    }

    private func guideShell(_ page: RecordingGuidePage) -> some View {
        VStack(spacing: 24) {
            HStack {
                Button("Close") {
                    Task { await flow.closeGuide() }
                }

                Spacer()

                if flow.canSkipGuide {
                    Button("Skip") {
                        Task { await flow.skipGuide() }
                    }
                }
            }

            Spacer()

            Text(page.title)
                .font(.headline)
                .foregroundStyle(.white)

            Spacer()

            HStack {
                if page != .tripod {
                    Button("Back") {
                        Task { await flow.backGuide() }
                    }
                }

                Spacer()

                Button(page == .reminders ? "Camera" : "Next") {
                    Task { await flow.advanceGuide() }
                }
            }
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white)
        .padding(32)
        .disabled(flow.isTransitioning)
    }
}

private extension RecordingGuidePage {
    var title: String {
        switch self {
        case .tripod: "Tripod Setup"
        case .height: "Height Guidelines"
        case .zoom: "Zoom Guidelines"
        case .reminders: "Reminders"
        }
    }
}
