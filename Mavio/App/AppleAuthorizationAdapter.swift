import AuthenticationServices
import SwiftUI
import UIKit

@MainActor
final class AppleAuthorizationAdapter: NSObject, ObservableObject {
    private weak var sourceAnchor: UIWindow?
    private var controller: ASAuthorizationController?
    private var presentationContext: AppleAuthorizationPresentationContext?
    private var continuation: CheckedContinuation<String, Error>?

    func bindPresentationAnchor(_ anchor: UIWindow?) {
        sourceAnchor = anchor
    }

    func authorize() async throws -> String {
        try Task.checkCancellation()
        guard continuation == nil else { throw AppleAuthorizationFailure.invalidIdentityToken }
        guard let sourceAnchor,
              !sourceAnchor.isHidden,
              sourceAnchor.windowScene?.activationState == .foregroundActive else {
            throw AppleAuthorizationFailure.missingPresentationAnchor
        }
        let presentationContext = AppleAuthorizationPresentationContext(anchor: sourceAnchor)
        self.presentationContext = presentationContext
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                self.continuation = continuation
                let request = ASAuthorizationAppleIDProvider().createRequest()
                let controller = ASAuthorizationController(authorizationRequests: [request])
                self.controller = controller
                controller.delegate = self
                controller.presentationContextProvider = presentationContext
                guard !Task.isCancelled else {
                    self.cancelAuthorization()
                    return
                }
                controller.performRequests()
            }
        } onCancel: {
            Task { @MainActor [weak self] in
                self?.cancelAuthorization()
            }
        }
    }

    private func cancelAuthorization() {
        guard continuation != nil else { return }
        controller?.cancel()
        finish(.failure(CancellationError()))
    }

    private func finish(_ result: Result<String, Error>) {
        guard let continuation else { return }
        self.continuation = nil
        controller = nil
        presentationContext = nil
        continuation.resume(with: result)
    }
}

extension AppleAuthorizationAdapter: ASAuthorizationControllerDelegate {
    func authorizationController(
        controller: ASAuthorizationController,
        didCompleteWithAuthorization authorization: ASAuthorization
    ) {
        guard controller === self.controller else { return }
        guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
              let identityToken = credential.identityToken,
              let token = String(data: identityToken, encoding: .utf8),
              !token.isEmpty else {
            finish(.failure(AppleAuthorizationFailure.invalidIdentityToken))
            return
        }
        finish(.success(token))
    }

    func authorizationController(
        controller: ASAuthorizationController,
        didCompleteWithError error: any Error
    ) {
        guard controller === self.controller else { return }
        if (error as? ASAuthorizationError)?.code == ASAuthorizationError.Code.canceled {
            finish(.failure(AppleAuthorizationFailure.cancelled))
        } else {
            finish(.failure(error))
        }
    }
}

@MainActor
private final class AppleAuthorizationPresentationContext:
    NSObject,
    ASAuthorizationControllerPresentationContextProviding {
    let anchor: ASPresentationAnchor

    init(anchor: ASPresentationAnchor) {
        self.anchor = anchor
    }

    func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        anchor
    }
}

struct ApplePresentationAnchorReader: UIViewRepresentable {
    let onChange: @MainActor (UIWindow?) -> Void

    func makeUIView(context: Context) -> ApplePresentationAnchorView {
        ApplePresentationAnchorView(onChange: onChange)
    }

    func updateUIView(_ view: ApplePresentationAnchorView, context: Context) {
        view.onChange = onChange
    }

    static func dismantleUIView(_ view: ApplePresentationAnchorView, coordinator: Void) {
        view.onChange(nil)
        view.onChange = { _ in }
    }
}

final class ApplePresentationAnchorView: UIView {
    var onChange: @MainActor (UIWindow?) -> Void

    init(onChange: @escaping @MainActor (UIWindow?) -> Void) {
        self.onChange = onChange
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        isHidden = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        onChange(window)
    }
}
