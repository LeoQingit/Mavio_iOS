import Foundation
@_spi(AuthSessionRefreshLoading) @_spi(SessionEpochFencing) @testable import MavioNetwork
import SwiftUI
import UIKit
import XCTest
@testable import Mavio

final class NetworkWiringTests: XCTestCase {
    func testBeginTransitionRetiresLeaseAndClosesAdmission() throws {
        let controller = SessionEpochController()
        let lease = try controller.acquireNetworkRequestEpochLease()

        let transition = controller.beginTransition()

        XCTAssertThrowsError(try lease.checkActive()) { error in
            XCTAssertTrue(error is CancellationError)
        }
        XCTAssertThrowsError(try controller.acquireNetworkRequestEpochLease()) { error in
            XCTAssertTrue(error is CancellationError)
        }
        XCTAssertTrue(controller.open(transition))
        XCTAssertEqual(try controller.acquireNetworkRequestEpochLease().epoch.rawValue, 1)
    }

    func testTransitionLinearizesBeforeConcurrentLeaseFinish() throws {
        let transitionEntered = DispatchSemaphore(value: 0)
        let releaseTransition = DispatchSemaphore(value: 0)
        let transitionCompleted = DispatchSemaphore(value: 0)
        let finishContended = DispatchSemaphore(value: 0)
        let finishCompleted = DispatchSemaphore(value: 0)
        let cancellationObserved = DispatchSemaphore(value: 0)
        let controller = SessionEpochController(
            afterClosingAdmissionBeforeRetiringLeasesForTesting: {
                transitionEntered.signal()
                releaseTransition.wait()
            },
            afterContendedLeaseFinishForTesting: {
                finishContended.signal()
            }
        )
        let lease = try controller.acquireNetworkRequestEpochLease()
        lease.installCancellation { cancellationObserved.signal() }

        DispatchQueue.global().async {
            _ = controller.beginTransition()
            transitionCompleted.signal()
        }
        XCTAssertEqual(transitionEntered.wait(timeout: .now() + 1), .success)

        DispatchQueue.global().async {
            lease.finish()
            finishCompleted.signal()
        }

        guard finishContended.wait(timeout: .now() + 1) == .success else {
            releaseTransition.signal()
            _ = transitionCompleted.wait(timeout: .now() + 1)
            _ = finishCompleted.wait(timeout: .now() + 1)
            XCTFail("lease finish did not contend on the transition-held controller lock")
            return
        }

        releaseTransition.signal()
        XCTAssertEqual(transitionCompleted.wait(timeout: .now() + 1), .success)
        XCTAssertEqual(finishCompleted.wait(timeout: .now() + 1), .success)
        XCTAssertEqual(cancellationObserved.wait(timeout: .now() + 1), .success)
        XCTAssertThrowsError(try lease.checkActive())
        XCTAssertEqual(controller.activeLeaseCountForTesting, 0)
    }

    func testTransitionLinearizesBeforeOutcomeCommitWhileLeaseRemainsBorrowed() throws {
        let transitionEntered = DispatchSemaphore(value: 0)
        let releaseTransition = DispatchSemaphore(value: 0)
        let transitionReachedCancellationLoop = DispatchSemaphore(value: 0)
        let releaseTransitionCancellation = DispatchSemaphore(value: 0)
        let transitionCompleted = DispatchSemaphore(value: 0)
        let commitContended = DispatchSemaphore(value: 0)
        let commitCompleted = DispatchSemaphore(value: 0)
        let commitRejected = DispatchSemaphore(value: 0)
        let cancellationObserved = DispatchSemaphore(value: 0)
        let controller = SessionEpochController(
            afterClosingAdmissionBeforeRetiringLeasesForTesting: {
                transitionEntered.signal()
                releaseTransition.wait()
            },
            beforeInvokingRetiredLeaseCancellationsForTesting: {
                transitionReachedCancellationLoop.signal()
                releaseTransitionCancellation.wait()
            },
            afterContendedLeaseCheckForTesting: {
                commitContended.signal()
            }
        )
        let lease = try controller.acquireNetworkRequestEpochLease()
        lease.installCancellation { cancellationObserved.signal() }

        DispatchQueue.global().async {
            _ = controller.beginTransition()
            transitionCompleted.signal()
        }
        XCTAssertEqual(transitionEntered.wait(timeout: .now() + 1), .success)

        DispatchQueue.global().async {
            do {
                try lease.checkActive()
            } catch is CancellationError {
                commitRejected.signal()
            } catch {}
            commitCompleted.signal()
        }

        guard commitContended.wait(timeout: .now() + 1) == .success else {
            releaseTransition.signal()
            releaseTransitionCancellation.signal()
            _ = transitionCompleted.wait(timeout: .now() + 1)
            _ = commitCompleted.wait(timeout: .now() + 1)
            XCTFail("lease activity check did not contend on the transition-held controller lock")
            return
        }
        releaseTransition.signal()
        XCTAssertEqual(transitionReachedCancellationLoop.wait(timeout: .now() + 1), .success)
        XCTAssertEqual(commitCompleted.wait(timeout: .now() + 1), .success)
        XCTAssertEqual(commitRejected.wait(timeout: .now() + 1), .success)
        XCTAssertEqual(cancellationObserved.wait(timeout: .now() + 1), .success)
        releaseTransitionCancellation.signal()
        XCTAssertEqual(transitionCompleted.wait(timeout: .now() + 1), .success)
    }

    func testOutcomeCommitLinearizesBeforeLaterTransitionWhileLeaseRemainsBorrowed() throws {
        let controller = SessionEpochController()
        let lease = try controller.acquireNetworkRequestEpochLease()

        XCTAssertNoThrow(try lease.checkActive())
        _ = controller.beginTransition()

        XCTAssertThrowsError(try lease.checkActive())
        lease.finish()
        XCTAssertEqual(controller.activeLeaseCountForTesting, 0)
    }

    func testLosingLeaseFinishPublishesRetirementBeforeTransitionCancellationLoop() throws {
        let transitionReachedCancellationLoop = DispatchSemaphore(value: 0)
        let releaseTransitionCancellation = DispatchSemaphore(value: 0)
        let transitionCompleted = DispatchSemaphore(value: 0)
        let finishStarted = DispatchSemaphore(value: 0)
        let finishCompleted = DispatchSemaphore(value: 0)
        let cancellationObserved = DispatchSemaphore(value: 0)
        let controller = SessionEpochController(
            beforeInvokingRetiredLeaseCancellationsForTesting: {
                transitionReachedCancellationLoop.signal()
                releaseTransitionCancellation.wait()
            }
        )
        let lease = try controller.acquireNetworkRequestEpochLease()
        lease.installCancellation { cancellationObserved.signal() }

        DispatchQueue.global().async {
            _ = controller.beginTransition()
            transitionCompleted.signal()
        }
        XCTAssertEqual(transitionReachedCancellationLoop.wait(timeout: .now() + 1), .success)

        DispatchQueue.global().async {
            finishStarted.signal()
            lease.finish()
            finishCompleted.signal()
        }
        XCTAssertEqual(finishStarted.wait(timeout: .now() + 1), .success)
        XCTAssertEqual(cancellationObserved.wait(timeout: .now() + 1), .success)
        XCTAssertEqual(finishCompleted.wait(timeout: .now() + 1), .success)
        XCTAssertEqual(transitionCompleted.wait(timeout: .now() + 0.1), .timedOut)

        releaseTransitionCancellation.signal()
        XCTAssertEqual(transitionCompleted.wait(timeout: .now() + 1), .success)
        XCTAssertThrowsError(try lease.checkActive())
        XCTAssertEqual(controller.activeLeaseCountForTesting, 0)
    }

    func testRetiredLeaseCancelsLateInstalledCancellationAction() throws {
        let controller = SessionEpochController()
        let lease = try controller.acquireNetworkRequestEpochLease()
        let task = Task<Void, Never> {
            try? await Task.sleep(for: .seconds(30))
        }

        _ = controller.beginTransition()
        lease.installCancellation {
            task.cancel()
        }

        XCTAssertTrue(task.isCancelled)
    }

    func testBeginTransitionInvokesInstalledNativeCancellationAction() throws {
        let controller = SessionEpochController()
        let lease = try controller.acquireNetworkRequestEpochLease()
        let task = Task<Void, Never> {
            try? await Task.sleep(for: .seconds(30))
        }
        lease.installCancellation {
            task.cancel()
        }
        XCTAssertFalse(task.isCancelled)

        _ = controller.beginTransition()

        XCTAssertTrue(task.isCancelled)
    }

    func testLeaseFinishIsIdempotentAndRemovesActiveRegistration() throws {
        let controller = SessionEpochController()
        let lease = try controller.acquireNetworkRequestEpochLease()
        XCTAssertEqual(controller.activeLeaseCountForTesting, 1)

        lease.finish()
        lease.finish()

        XCTAssertEqual(controller.activeLeaseCountForTesting, 0)
    }

    func testLeaseFinishLinearizesBeforeLaterTransition() throws {
        let controller = SessionEpochController()
        let lease = try controller.acquireNetworkRequestEpochLease()
        let cancellationObserved = DispatchSemaphore(value: 0)
        lease.installCancellation { cancellationObserved.signal() }

        lease.finish()
        _ = controller.beginTransition()

        XCTAssertEqual(cancellationObserved.wait(timeout: .now() + 0.1), .timedOut)
        XCTAssertEqual(controller.activeLeaseCountForTesting, 0)
    }

    func testStaleTransitionCannotReopenOlderEpoch() throws {
        let controller = SessionEpochController()
        let firstTransition = controller.beginTransition()
        XCTAssertTrue(controller.open(firstTransition))

        let secondTransition = controller.beginTransition()

        XCTAssertFalse(controller.open(firstTransition))
        XCTAssertTrue(controller.open(secondTransition))
        XCTAssertEqual(try controller.acquireNetworkRequestEpochLease().epoch.rawValue, 2)
    }

    func testCloseRetiresLeasesAndPermanentlyClosesAdmission() throws {
        let controller = SessionEpochController()
        let lease = try controller.acquireNetworkRequestEpochLease()

        controller.close()

        XCTAssertThrowsError(try lease.checkActive()) { error in
            XCTAssertTrue(error is CancellationError)
        }
        XCTAssertThrowsError(try controller.acquireNetworkRequestEpochLease()) { error in
            XCTAssertTrue(error is CancellationError)
        }
    }

    func testClosePreventsInFlightTransitionFromReopeningAdmission() throws {
        let controller = SessionEpochController()
        let transition = controller.beginTransition()

        controller.close()

        XCTAssertFalse(controller.open(transition))
        XCTAssertThrowsError(try controller.acquireNetworkRequestEpochLease()) { error in
            XCTAssertTrue(error is CancellationError)
        }
    }

    func testGCSCheckRangeEndpointUsesExternalDestinationAndParsesPermanentRedirectRange() throws {
        let uploadURL = URL(string: "https://storage.googleapis.com/upload/session")!
        let endpoint = try GCSEndpoints.checkUploadRange(url: uploadURL, size: 42)

        guard case .external(let destination) = endpoint.destination else {
            XCTFail("GCS check-range must use an external destination")
            return
        }
        XCTAssertEqual(destination.url, uploadURL)
        XCTAssertEqual(endpoint.headers["Content-Length"], "0")
        XCTAssertEqual(endpoint.headers["Content-Range"], "bytes */42")

        guard case .uploadData(let data, let options) = endpoint.task else {
            XCTFail("GCS check-range must use an upload task so 308 can be opt-in success")
            return
        }
        XCTAssertTrue(data.isEmpty)
        XCTAssertNil(options.progressCallbackQueue)
        XCTAssertTrue(endpoint.acceptableStatusCodes.contains(HTTPStatusCode.ok.rawValue))
        XCTAssertTrue(endpoint.acceptableStatusCodes.contains(HTTPStatusCode.created.rawValue))
        XCTAssertTrue(endpoint.acceptableStatusCodes.contains(HTTPStatusCode.permanentRedirect.rawValue))
        XCTAssertFalse(endpoint.acceptableStatusCodes.contains(HTTPStatusCode.badRequest.rawValue))
        XCTAssertFalse(endpoint.acceptableStatusCodes.contains(HTTPStatusCode.internalServerError.rawValue))

        let response = HTTPURLResponse(
            url: uploadURL,
            statusCode: HTTPStatusCode.permanentRedirect.rawValue,
            httpVersion: nil,
            headerFields: ["Range": "bytes=0-40"]
        )!
        let decoded = try decodeCustom(endpoint.responseDecoder, response: response, data: Data())
        XCTAssertEqual(decoded.status, .incomplete(range: "0-40"))
        XCTAssertEqual(decoded.range, "0-40")
        XCTAssertEqual(decoded.uploadedBytes, 41)
    }

    func testGCSCheckRangeEndpointUsesUploadOptimizedTimeoutProfile() throws {
        let uploadURL = URL(string: "https://storage.googleapis.com/upload/session")!
        let endpoint = try GCSEndpoints.checkUploadRange(url: uploadURL, size: 42)

        guard case .uploadData(let data, let options) = endpoint.task else {
            XCTFail("GCS check-range must use uploadData")
            return
        }

        XCTAssertTrue(data.isEmpty)
        XCTAssertEqual(options.timeoutProfile, .uploadOptimized)
    }

    func testGCSCheckRangeEndpointDistinguishesCompletedUpload() throws {
        let uploadURL = URL(string: "https://storage.googleapis.com/upload/session")!
        let endpoint = try GCSEndpoints.checkUploadRange(url: uploadURL, size: 42)
        let response = HTTPURLResponse(
            url: uploadURL,
            statusCode: HTTPStatusCode.ok.rawValue,
            httpVersion: nil,
            headerFields: [:]
        )!

        let decoded = try decodeCustom(endpoint.responseDecoder, response: response, data: Data())

        XCTAssertEqual(decoded.status, .complete(size: 42))
        XCTAssertNil(decoded.range)
        XCTAssertEqual(decoded.uploadedBytes, 42)
    }

    func testGCSCheckRangeEndpointRejectsPermanentRedirectWithNonEmptyBody() throws {
        let uploadURL = URL(string: "https://storage.googleapis.com/upload/session")!
        let endpoint = try GCSEndpoints.checkUploadRange(url: uploadURL, size: 42)
        let response = HTTPURLResponse(
            url: uploadURL,
            statusCode: HTTPStatusCode.permanentRedirect.rawValue,
            httpVersion: nil,
            headerFields: ["Range": "bytes=0-40"]
        )!

        XCTAssertThrowsError(
            try decodeCustom(endpoint.responseDecoder, response: response, data: Data("unexpected".utf8))
        ) { error in
            guard case NetworkError.invalidResponse = error else {
                return XCTFail("Expected invalidResponse, got \(error)")
            }
        }
    }

    func testGCSCheckRangeEndpointTreatsCompletedStatusAsCompleteWhenBodyIsPresent() throws {
        let uploadURL = URL(string: "https://storage.googleapis.com/upload/session")!
        let endpoint = try GCSEndpoints.checkUploadRange(url: uploadURL, size: 42)
        let response = HTTPURLResponse(
            url: uploadURL,
            statusCode: HTTPStatusCode.created.rawValue,
            httpVersion: nil,
            headerFields: [:]
        )!

        let decoded = try decodeCustom(
            endpoint.responseDecoder,
            response: response,
            data: Data(#"{"ignored":true}"#.utf8)
        )

        XCTAssertEqual(decoded.status, .complete(size: 42))
        XCTAssertNil(decoded.range)
        XCTAssertEqual(decoded.uploadedBytes, 42)
    }

    func testGCSCheckRangeEndpointParsesRangeHeaderCaseInsensitively() throws {
        let uploadURL = URL(string: "https://storage.googleapis.com/upload/session")!
        let endpoint = try GCSEndpoints.checkUploadRange(url: uploadURL, size: 42)
        let response = HTTPURLResponse(
            url: uploadURL,
            statusCode: HTTPStatusCode.permanentRedirect.rawValue,
            httpVersion: nil,
            headerFields: ["RANGE": "bytes=0-40"]
        )!

        let decoded = try decodeCustom(endpoint.responseDecoder, response: response, data: Data())

        XCTAssertEqual(decoded.status, .incomplete(range: "0-40"))
        XCTAssertEqual(decoded.range, "0-40")
        XCTAssertEqual(decoded.uploadedBytes, 41)
    }

    func testGCSCheckRangeEndpointRejectsUnexpectedNoContentResponse() throws {
        let uploadURL = URL(string: "https://storage.googleapis.com/upload/session")!
        let endpoint = try GCSEndpoints.checkUploadRange(url: uploadURL, size: 42)
        let response = HTTPURLResponse(
            url: uploadURL,
            statusCode: HTTPStatusCode.noContent.rawValue,
            httpVersion: nil,
            headerFields: [:]
        )!

        XCTAssertThrowsError(
            try decodeCustom(endpoint.responseDecoder, response: response, data: Data())
        ) { error in
            guard case NetworkError.invalidResponse = error else {
                return XCTFail("Expected invalidResponse, got \(error)")
            }
        }
    }

    func testGCSCheckRangeEndpointRejectsMalformedAndOutOfBoundsRanges() throws {
        let uploadURL = URL(string: "https://storage.googleapis.com/upload/session")!
        let endpoint = try GCSEndpoints.checkUploadRange(url: uploadURL, size: 42)
        let invalidRanges = [
            "bytes=1-40",
            "bytes=0-42",
            "bytes=0-",
            "bytes=0-+40",
            "bytes=0--1",
            "0-40",
            "bytes=0-40,41-42"
        ]

        for range in invalidRanges {
            let response = HTTPURLResponse(
                url: uploadURL,
                statusCode: HTTPStatusCode.permanentRedirect.rawValue,
                httpVersion: nil,
                headerFields: ["Range": range]
            )!

            XCTAssertThrowsError(
                try decodeCustom(endpoint.responseDecoder, response: response, data: Data()),
                "Range \(range) should be rejected"
            ) { error in
                guard case NetworkError.invalidResponse = error else {
                    return XCTFail("Expected invalidResponse for \(range), got \(error)")
                }
            }
        }
    }

    func testGCSCheckRangeEndpointTreatsPermanentRedirectWithoutRangeAsNonePersisted() throws {
        let uploadURL = URL(string: "https://storage.googleapis.com/upload/session")!
        let endpoint = try GCSEndpoints.checkUploadRange(url: uploadURL, size: 42)
        let response = HTTPURLResponse(
            url: uploadURL,
            statusCode: HTTPStatusCode.permanentRedirect.rawValue,
            httpVersion: nil,
            headerFields: [:]
        )!

        let decoded = try decodeCustom(endpoint.responseDecoder, response: response, data: Data())

        XCTAssertEqual(decoded.status, .nonePersisted)
        XCTAssertNil(decoded.range)
        XCTAssertEqual(decoded.uploadedBytes, 0)
    }

    func testGCSCheckRangeEndpointMapsExternalClientAndServerFailuresToHTTPStatus() async throws {
        for status in [HTTPStatusCode.badRequest, .internalServerError] {
            let body = #"{"code":"BackendShaped","msg":"must stay generic"}"#.data(using: .utf8)!
            ExternalUploadFailureURLProtocol.state.reset(status: status, body: body)
            let managedSession = URLSessionNetworkSession.makeCustomSession { configuration in
                configuration.protocolClasses = [ExternalUploadFailureURLProtocol.self]
            }
            defer { managedSession.invalidateAndCancel() }
            let client = makeClient(managedSession: managedSession)
            let endpoint = try GCSEndpoints.checkUploadRange(
                url: URL(string: "https://storage.googleapis.com/upload/session")!,
                size: 42
            )

            do {
                _ = try await client.send(endpoint)
                XCTFail("Expected external failure for \(status)")
            } catch NetworkError.httpStatus(let statusCode, let data) {
                XCTAssertEqual(statusCode, status.rawValue)
                XCTAssertEqual(data.data, body)
            } catch NetworkError.backend {
                XCTFail("External GCS failure must not decode backend envelopes")
            } catch {
                XCTFail("Expected httpStatus for \(status), got \(error)")
            }
        }
    }

    func testGCSCheckRangeThrowingFactoryRejectsPollutedUploadURLs() throws {
        let validURL = URL(string: "https://storage.googleapis.com/upload/session")!
        let endpoint = try GCSEndpoints.checkUploadRange(url: validURL, size: 42)

        guard case .external(let destination) = endpoint.destination else {
            XCTFail("GCS check-range must use an external destination")
            return
        }
        XCTAssertEqual(destination.url, validURL)

        let invalidURLs = [
            URL(string: "http://storage.googleapis.com/upload/session")!,
            URL(string: "https://storage.googleapis.com@evil.example/upload/session")!,
            URL(string: "https://attacker.storage.googleapis.com/upload/session")!,
            URL(string: "https://storage.googleapis.com.evil.example/upload/session")!,
            URL(string: "https://generativelanguage.googleapis.com/upload/session")!,
            URL(string: "https://storage.googleapis.com/upload/session#token=secret")!,
            URL(string: "https://storage.googleapis.com/not-upload/session")!,
            URL(string: "https://storage.googleapis.com/upload%2f..%2fsecret")!,
            URL(string: "https://storage.googleapis.com/upload/%2e%2e/secret")!,
            URL(string: "https://storage.googleapis.com/upload/%2e/secret")!,
            URL(string: "https://storage.googleapis.com/upload%5csecret")!,
            URL(string: "https://storage.googleapis.com/upload/%252fsecret")!,
            URL(string: "https://storage.googleapis.com/upload/%255csecret")!,
            URL(string: "https://storage.googleapis.com/upload/%00/secret")!,
            URL(string: "https://storage.googleapis.com/upload/%1f/secret")!,
            URL(string: "https://storage.googleapis.com/upload/%7f/secret")!
        ]

        for url in invalidURLs {
            XCTAssertThrowsError(
                try GCSEndpoints.checkUploadRange(url: url, size: 42),
                "URL \(url) should be rejected"
            ) { error in
                guard case NetworkError.invalidURL = error else {
                    return XCTFail("Expected invalidURL for \(url), got \(error)")
                }
            }
        }
    }

    func testGCSCheckUploadRangeRejectsNegativeSize() throws {
        let uploadURL = URL(string: "https://storage.googleapis.com/upload/session")!

        XCTAssertThrowsError(
            try GCSEndpoints.checkUploadRange(url: uploadURL, size: -1)
        ) { error in
            guard case NetworkError.invalidRequest = error else {
                return XCTFail("Expected invalidRequest, got \(error)")
            }
        }
    }

    func testGeminiUploadEndpointsKeepDestinationBoundariesExplicit() throws {
        let directInit = try GeminiUploadEndpoints.directInit(
            apiKey: "key",
            fileSize: 10,
            mimeType: "video/mp4",
            displayName: "clip"
        )
        let directUpload = try GeminiUploadEndpoints.directFileUpload(
            uploadURL: URL(string: "https://generativelanguage.googleapis.com/upload")!,
            fileData: Data([1, 2, 3])
        )
        let forwardedInit = try GeminiUploadEndpoints.forwardedInit(
            path: try MavioPath.dynamic("/gemini/upload"),
            fileSize: 10,
            mimeType: "video/mp4",
            displayName: "clip"
        )

        guard case .external = directInit.destination else {
            XCTFail("Direct Gemini init must be external")
            return
        }
        guard case .external = directUpload.destination else {
            XCTFail("Direct Gemini upload must be external")
            return
        }
        guard case .mavio(let path, let auth) = forwardedInit.destination else {
            XCTFail("Forwarded Gemini init must be a Mavio destination")
            return
        }

        XCTAssertEqual(path.value, "/gemini/upload")
        XCTAssertEqual(auth, .refreshable)
        XCTAssertEqual(forwardedInit.replayPolicy, .replaySafe)
        XCTAssertEqual(forwardedInit.transportRetryPolicy, .disabled)
        XCTAssertEqual(directInit.headers["x-goog-api-key"], "key")
        XCTAssertNil(directUpload.headers["Authorization"])
    }

    func testGeminiDirectInitBuildsStartHeadersAndDisplayNameBody() throws {
        let endpoint = try GeminiUploadEndpoints.directInit(
            apiKey: "api-key",
            fileSize: 123,
            mimeType: "video/mp4",
            displayName: "Demo Clip"
        )

        XCTAssertEqual(endpoint.method, .post)
        XCTAssertEqual(endpoint.headers["X-Goog-Upload-Protocol"], "resumable")
        XCTAssertEqual(endpoint.headers["X-Goog-Upload-Command"], "start")
        XCTAssertEqual(endpoint.headers["X-Goog-Upload-Header-Content-Length"], "123")
        XCTAssertEqual(endpoint.headers["X-Goog-Upload-Header-Content-Type"], "video/mp4")
        XCTAssertEqual(endpoint.headers["Content-Type"], "application/json")
        XCTAssertEqual(endpoint.headers["x-goog-api-key"], "api-key")

        let body = try jsonBodyObject(from: endpoint.task)
        let file = try XCTUnwrap(body["file"] as? [String: Any])
        XCTAssertEqual(file["display_name"] as? String, "Demo Clip")
    }

    func testGeminiInitRejectsNegativeFileSize() throws {
        XCTAssertThrowsError(
            try GeminiUploadEndpoints.directInit(
                apiKey: "api-key",
                fileSize: -1,
                mimeType: "video/mp4",
                displayName: "Demo Clip"
            )
        ) { error in
            guard case NetworkError.invalidRequest = error else {
                return XCTFail("Expected invalidRequest, got \(error)")
            }
        }
    }

    func testGeminiForwardedInitRejectsNegativeFileSize() throws {
        XCTAssertThrowsError(
            try GeminiUploadEndpoints.forwardedInit(
                path: try MavioPath.dynamic("/gemini/upload"),
                fileSize: -1,
                mimeType: "video/mp4",
                displayName: "Demo Clip"
            )
        ) { error in
            guard case NetworkError.invalidRequest = error else {
                return XCTFail("Expected invalidRequest, got \(error)")
            }
        }
    }

    func testGeminiDirectDataUploadThrowingFactoryRejectsPollutedURLsAndBuildsFinalizeHeaders() throws {
        let uploadURL = URL(string: "https://generativelanguage.googleapis.com/upload/session")!
        let fileData = Data([1, 2, 3])
        let endpoint = try GeminiUploadEndpoints.directFileUpload(
            uploadURL: uploadURL,
            fileData: fileData
        )

        guard case .external(let destination) = endpoint.destination else {
            XCTFail("Direct Gemini upload must use an external destination")
            return
        }
        XCTAssertEqual(destination.url, uploadURL)
        XCTAssertEqual(endpoint.method, .post)
        XCTAssertEqual(endpoint.replayPolicy, .automatic)
        XCTAssertEqual(endpoint.transportRetryPolicy, .disabled)
        XCTAssertEqual(endpoint.headers["Content-Length"], "3")
        XCTAssertEqual(endpoint.headers["X-Goog-Upload-Offset"], "0")
        XCTAssertEqual(endpoint.headers["X-Goog-Upload-Command"], "upload, finalize")
        XCTAssertNil(endpoint.headers["Authorization"])

        guard case .uploadData(let data, let options) = endpoint.task else {
            XCTFail("Direct Gemini data upload must use uploadData")
            return
        }
        XCTAssertEqual(data, fileData)
        XCTAssertNil(options.progressCallbackQueue)

        let invalidURLs = [
            URL(string: "http://generativelanguage.googleapis.com/upload/session")!,
            URL(string: "https://generativelanguage.googleapis.com@evil.example/upload/session")!,
            URL(string: "https://attacker.generativelanguage.googleapis.com/upload/session")!,
            URL(string: "https://generativelanguage.googleapis.com.evil.example/upload/session")!,
            URL(string: "https://storage.googleapis.com/upload/session")!,
            URL(string: "https://generativelanguage.googleapis.com/upload/session#token=secret")!,
            URL(string: "https://generativelanguage.googleapis.com/not-upload/session")!,
            URL(string: "https://generativelanguage.googleapis.com/upload%2f..%2fsecret")!,
            URL(string: "https://generativelanguage.googleapis.com/upload/%2e%2e/secret")!,
            URL(string: "https://generativelanguage.googleapis.com/upload/%2e/secret")!,
            URL(string: "https://generativelanguage.googleapis.com/upload%5csecret")!,
            URL(string: "https://generativelanguage.googleapis.com/upload/%252fsecret")!,
            URL(string: "https://generativelanguage.googleapis.com/upload/%255csecret")!,
            URL(string: "https://generativelanguage.googleapis.com/upload/%00/secret")!,
            URL(string: "https://generativelanguage.googleapis.com/upload/%1f/secret")!,
            URL(string: "https://generativelanguage.googleapis.com/upload/%7f/secret")!
        ]

        for url in invalidURLs {
            XCTAssertThrowsError(
                try GeminiUploadEndpoints.directFileUpload(uploadURL: url, fileData: fileData),
                "URL \(url) should be rejected"
            ) { error in
                guard case NetworkError.invalidURL = error else {
                    return XCTFail("Expected invalidURL for \(url), got \(error)")
                }
            }
        }
    }

    func testGeminiDirectDataUploadUsesLargeFileTimeoutProfile() throws {
        let uploadURL = URL(string: "https://generativelanguage.googleapis.com/upload/session")!
        let fileData = Data([1, 2, 3])
        let endpoint = try GeminiUploadEndpoints.directFileUpload(
            uploadURL: uploadURL,
            fileData: fileData
        )

        guard case .uploadData(let data, let options) = endpoint.task else {
            XCTFail("Direct Gemini data upload must use uploadData")
            return
        }

        XCTAssertEqual(data, fileData)
        XCTAssertEqual(options.timeoutProfile, .largeFileUploadOptimized)
    }

    func testGeminiDirectDataUploadOverloadDocumentsMemoryBackedSmallPayloadPolicy() throws {
        let source = try appRequestSource(named: "GeminiUploadRequests.swift")
        let overloadDocumentation = try XCTUnwrap(
            source.prefix(
                before: "public static func directFileUpload(\n        uploadURL: URL,\n        fileData: Data"
            )?.suffix(400)
        )

        XCTAssertTrue(overloadDocumentation.contains("Memory-backed small-payload upload API"))
        XCTAssertTrue(overloadDocumentation.contains("Large Gemini uploads should use the file-backed"))
    }

    func testGeminiDirectFileUploadThrowingFactoryUsesUploadFileTask() throws {
        let uploadURL = URL(string: "https://generativelanguage.googleapis.com/upload/session")!
        let fileURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension("mp4")
        let fileData = Data([1, 2, 3, 4, 5])
        try fileData.write(to: fileURL)
        defer { try? FileManager.default.removeItem(at: fileURL) }

        let endpoint = try GeminiUploadEndpoints.directFileUpload(
            uploadURL: uploadURL,
            fileURL: fileURL
        )

        XCTAssertEqual(endpoint.headers["Content-Length"], "\(fileData.count)")
        XCTAssertEqual(endpoint.replayPolicy, .automatic)
        XCTAssertEqual(endpoint.transportRetryPolicy, .disabled)
        XCTAssertEqual(endpoint.headers["X-Goog-Upload-Offset"], "0")
        XCTAssertEqual(endpoint.headers["X-Goog-Upload-Command"], "upload, finalize")

        guard case .uploadFile(let url, let options) = endpoint.task else {
            XCTFail("Direct Gemini file upload must use uploadFile")
            return
        }
        XCTAssertEqual(url, fileURL)
        XCTAssertNil(options.progressCallbackQueue)

        XCTAssertThrowsError(
            try GeminiUploadEndpoints.directFileUpload(
                uploadURL: URL(string: "https://evil.example/upload/session")!,
                fileURL: fileURL
            )
        ) { error in
            guard case NetworkError.invalidURL = error else {
                return XCTFail("Expected invalidURL, got \(error)")
            }
        }
    }

    func testGeminiDirectFileUploadUsesLargeFileTimeoutProfile() throws {
        let uploadURL = URL(string: "https://generativelanguage.googleapis.com/upload/session")!
        let fileData = Data([1, 2, 3, 4, 5])
        let fileURL = try temporaryUploadFile(data: fileData)
        defer { try? FileManager.default.removeItem(at: fileURL) }

        let endpoint = try GeminiUploadEndpoints.directFileUpload(
            uploadURL: uploadURL,
            fileURL: fileURL
        )

        guard case .uploadFile(let url, let options) = endpoint.task else {
            XCTFail("Direct Gemini file upload must use uploadFile")
            return
        }

        XCTAssertEqual(url, fileURL)
        XCTAssertEqual(options.expectedFileSize, Int64(fileData.count))
        XCTAssertEqual(options.timeoutProfile, .largeFileUploadOptimized)
    }

    func testGeminiDirectFileUploadStoresExpectedFileSizeInUploadOptions() throws {
        let uploadURL = URL(string: "https://generativelanguage.googleapis.com/upload/session")!
        let fileURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension("mp4")
        let fileData = Data([1, 2, 3, 4, 5])
        try fileData.write(to: fileURL)
        defer { try? FileManager.default.removeItem(at: fileURL) }

        let endpoint = try GeminiUploadEndpoints.directFileUpload(
            uploadURL: uploadURL,
            fileURL: fileURL
        )

        XCTAssertEqual(endpoint.headers["Content-Length"], "\(fileData.count)")
        guard case .uploadFile(let url, let options) = endpoint.task else {
            XCTFail("Direct Gemini file upload must use uploadFile")
            return
        }
        XCTAssertEqual(url, fileURL)
        XCTAssertEqual(options.expectedFileSize, Int64(fileData.count))
    }

    func testGeminiDirectFileUploadRejectsMissingLocalFile() throws {
        let uploadURL = URL(string: "https://generativelanguage.googleapis.com/upload/session")!
        let missingFileURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension("mp4")
        XCTAssertFalse(FileManager.default.fileExists(atPath: missingFileURL.path))

        XCTAssertThrowsError(
            try GeminiUploadEndpoints.directFileUpload(
                uploadURL: uploadURL,
                fileURL: missingFileURL
            )
        ) { error in
            guard case NetworkError.fileNotFound(let path) = error else {
                return XCTFail("Expected fileNotFound, got \(error)")
            }
            XCTAssertEqual(path, missingFileURL.path)
        }
    }

    func testGeminiDirectFileUploadRejectsNonRegularLocalFile() throws {
        let uploadURL = URL(string: "https://generativelanguage.googleapis.com/upload/session")!
        let directoryURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: directoryURL) }

        XCTAssertThrowsError(
            try GeminiUploadEndpoints.directFileUpload(
                uploadURL: uploadURL,
                fileURL: directoryURL
            )
        ) { error in
            guard case NetworkError.invalidRequest(let reason) = error else {
                return XCTFail("Expected invalidRequest, got \(error)")
            }
            XCTAssertTrue(reason.localizedCaseInsensitiveContains("regular file"))
        }
    }

    func testUploadURLValidatorsRejectDoubleEncodedDotSegments() throws {
        let fileData = Data([1, 2, 3])

        for url in [
            URL(string: "https://storage.googleapis.com/upload/%252e/secret")!,
            URL(string: "https://storage.googleapis.com/upload/%252e%252e/secret")!
        ] {
            XCTAssertThrowsError(
                try GCSEndpoints.checkUploadRange(url: url, size: 42),
                "GCS URL \(url) should be rejected"
            ) { error in
                guard case NetworkError.invalidURL = error else {
                    return XCTFail("Expected invalidURL for \(url), got \(error)")
                }
            }
        }

        for url in [
            URL(string: "https://generativelanguage.googleapis.com/upload/%252e/session")!,
            URL(string: "https://generativelanguage.googleapis.com/upload/%252e%252e/session")!
        ] {
            XCTAssertThrowsError(
                try GeminiUploadEndpoints.directFileUpload(uploadURL: url, fileData: fileData),
                "Gemini URL \(url) should be rejected"
            ) { error in
                guard case NetworkError.invalidURL = error else {
                    return XCTFail("Expected invalidURL for \(url), got \(error)")
                }
            }
        }
    }

    func testUploadURLValidatorsRejectMalformedPercentWithEncodedTraversal() throws {
        let fileData = Data([1, 2, 3])

        for url in [
            URL(string: "https://storage.googleapis.com/upload/%2e%2e/%zz/session")!,
            URL(string: "https://storage.googleapis.com/upload/%252e%252e/%zz/session")!
        ] {
            XCTAssertThrowsError(
                try GCSEndpoints.checkUploadRange(url: url, size: 42),
                "GCS URL \(url) should be rejected"
            ) { error in
                guard case NetworkError.invalidURL = error else {
                    return XCTFail("Expected invalidURL for \(url), got \(error)")
                }
            }
        }

        for url in [
            URL(string: "https://generativelanguage.googleapis.com/upload/%2e%2e/%zz/session")!,
            URL(string: "https://generativelanguage.googleapis.com/upload/%252e%252e/%zz/session")!
        ] {
            XCTAssertThrowsError(
                try GeminiUploadEndpoints.directFileUpload(uploadURL: url, fileData: fileData),
                "Gemini URL \(url) should be rejected"
            ) { error in
                guard case NetworkError.invalidURL = error else {
                    return XCTFail("Expected invalidURL for \(url), got \(error)")
                }
            }
        }
    }

    func testUploadURLValidatorsUseSharedPathSafetyBoundary() throws {
        let gcsSource = try appRequestSource(named: "GCSRequests.swift")
        let geminiSource = try appRequestSource(named: "GeminiUploadRequests.swift")
        let uploadValidatorSource = try appRequestSource(named: "UploadURLValidator.swift")

        XCTAssertFalse(
            gcsSource.contains("private static func isValidUploadPath"),
            "GCS upload URL validation must not fork a local path-safety policy."
        )
        XCTAssertFalse(
            geminiSource.contains("private static func isValidUploadPath"),
            "Gemini upload URL validation must not fork a local path-safety policy."
        )
        XCTAssertTrue(
            gcsSource.contains("UploadURLValidator.validate"),
            "GCS upload URL validation must route through the shared app upload boundary."
        )
        XCTAssertTrue(
            geminiSource.contains("UploadURLValidator.validate"),
            "Gemini upload URL validation must route through the shared app upload boundary."
        )
        XCTAssertTrue(
            uploadValidatorSource.contains("NetworkPathSafety.isTraversalSafe"),
            "The shared app upload boundary must keep using the package path-safety policy."
        )
        XCTAssertFalse(uploadValidatorSource.contains("%2f"))
        XCTAssertFalse(uploadValidatorSource.contains("%5c"))
    }

    func testGeminiUploadInitDecoderRequiresUploadHeader() throws {
        let endpoint = try GeminiUploadEndpoints.directInit(
            apiKey: "key",
            fileSize: 10,
            mimeType: "video/mp4",
            displayName: "clip"
        )
        let missingHeaderResponse = HTTPURLResponse(
            url: URL(string: GeminiUploadConfig.uploadBaseURL)!,
            statusCode: HTTPStatusCode.ok.rawValue,
            httpVersion: nil,
            headerFields: [:]
        )!

        XCTAssertThrowsError(
            try decodeCustom(endpoint.responseDecoder, response: missingHeaderResponse, data: Data())
        ) { error in
            guard case NetworkError.invalidResponse = error else {
                return XCTFail("Expected invalidResponse, got \(error)")
            }
        }

        let pollutedHeaderResponse = HTTPURLResponse(
            url: URL(string: GeminiUploadConfig.uploadBaseURL)!,
            statusCode: HTTPStatusCode.ok.rawValue,
            httpVersion: nil,
            headerFields: ["x-goog-upload-url": "https://evil.example/upload/session"]
        )!
        XCTAssertThrowsError(
            try decodeCustom(endpoint.responseDecoder, response: pollutedHeaderResponse, data: Data())
        ) { error in
            guard case NetworkError.invalidURL = error else {
                return XCTFail("Expected invalidURL, got \(error)")
            }
        }

        for pollutedUploadURL in [
            "https://generativelanguage.googleapis.com/upload/%252fsecret",
            "https://generativelanguage.googleapis.com/upload/%255csecret"
        ] {
            let doubleEncodedSeparatorResponse = HTTPURLResponse(
                url: URL(string: GeminiUploadConfig.uploadBaseURL)!,
                statusCode: HTTPStatusCode.ok.rawValue,
                httpVersion: nil,
                headerFields: ["x-goog-upload-url": pollutedUploadURL]
            )!
            XCTAssertThrowsError(
                try decodeCustom(endpoint.responseDecoder, response: doubleEncodedSeparatorResponse, data: Data()),
                "Expected \(pollutedUploadURL) to be rejected"
            ) { error in
                guard case NetworkError.invalidURL = error else {
                    return XCTFail("Expected invalidURL, got \(error)")
                }
            }
        }

        let uploadURL = "https://generativelanguage.googleapis.com/upload/session"
        let headerResponse = HTTPURLResponse(
            url: URL(string: GeminiUploadConfig.uploadBaseURL)!,
            statusCode: HTTPStatusCode.ok.rawValue,
            httpVersion: nil,
            headerFields: ["x-goog-upload-url": uploadURL]
        )!
        XCTAssertEqual(
            try decodeCustom(endpoint.responseDecoder, response: headerResponse, data: Data()).uploadURL,
            uploadURL
        )

        let uppercaseHeaderResponse = HTTPURLResponse(
            url: URL(string: GeminiUploadConfig.uploadBaseURL)!,
            statusCode: HTTPStatusCode.ok.rawValue,
            httpVersion: nil,
            headerFields: ["X-Goog-Upload-URL": uploadURL]
        )!
        XCTAssertEqual(
            try decodeCustom(endpoint.responseDecoder, response: uppercaseHeaderResponse, data: Data()).uploadURL,
            uploadURL
        )
    }

    func testAppAPIClientCreatesConfiguredCustomSession() {
        let sessionOwner = MavioAPIClient.createCustomSession()
        defer { sessionOwner.invalidateAndCancel() }
        let sessionConfiguration = sessionOwner.configuration

        XCTAssertEqual(
            sessionConfiguration.timeoutIntervalForRequest,
            SessionConfiguration.default.timeoutIntervalForRequest
        )
        XCTAssertEqual(
            sessionConfiguration.timeoutIntervalForResource,
            SessionConfiguration.default.timeoutIntervalForResource
        )
        XCTAssertEqual(sessionConfiguration.httpMaximumConnectionsPerHost, 6)
        XCTAssertEqual(sessionConfiguration.requestCachePolicy, .reloadIgnoringLocalCacheData)
        XCTAssertNil(sessionConfiguration.urlCache)
    }

    func testAppAPIClientDoesNotExposeCustomURLSessionDelegateQueue() throws {
        let source = try appNetworkClientSource()

        XCTAssertFalse(
            source.range(
                of: #"public\s+static\s+func\s+createCustomSession\s*\([\s\S]*delegateQueue\s*:\s*OperationQueue\?"#,
                options: .regularExpression
            ) != nil,
            "App wiring must not expose URLSession delegateQueue; MavioNetwork owns a serial delegate queue"
        )
    }

    func testMavioAPIClientDoesNotExposePublicDelegateCustomSessionFactory() throws {
        let source = try appNetworkClientSource()

        XCTAssertFalse(
            source.range(
                of: #"public\s+static\s+func\s+createCustomSession\s*\((?:(?!\)\s*->)[\s\S])*\bdelegate\s*:\s*URLSessionDelegate\s*\?"#,
                options: .regularExpression
            ) != nil,
            "Production app API must not expose arbitrary URLSessionDelegate injection"
        )
    }

    func testMavioAPIClientSendDelegatesThroughSharedClient() throws {
        let source = try appNetworkClientSource()
        let sendBody = try XCTUnwrap(source.staticFunctionBody(named: "send"))

        XCTAssertTrue(
            sendBody.matches(#"try\s+await\s+shared\.send\s*\(\s*endpoint\s*,\s*progress\s*:\s*progressHandler\s*\)"#),
            "MavioAPIClient.send must delegate to the static shared client"
        )
        XCTAssertFalse(
            sendBody.contains("NetworkClient("),
            "MavioAPIClient.send must not instantiate a new NetworkClient"
        )
    }

    func testBeginAuthSessionCommitFacadeRemainsNonthrowing() throws {
        let source = try appNetworkClientSource()
        let body = try XCTUnwrap(source.staticFunctionBody(named: "beginAuthSessionCommit"))

        XCTAssertTrue(source.contains(
            "public static func beginAuthSessionCommit() async -> UInt64"
        ))
        XCTAssertFalse(source.contains(
            "public static func beginAuthSessionCommit() async throws -> UInt64"
        ))
        XCTAssertTrue(body.matches(#"try\?\s+await"#))
        XCTAssertTrue(body.matches(#"\?\?\s*0"#))
    }

    func testCommitAuthSessionRejectsReservedZeroGenerationAtCoordinatorBoundary() throws {
        let source = try appAuthSessionCoordinatorSource()

        XCTAssertTrue(source.contains("guard expectedSessionGeneration != 0,"))
    }

    func testProductionAppNetworkingRestrictsAuthSessionRefreshLoadingSPI() throws {
        let networkingDirectory = repositoryRoot()
            .appendingPathComponent("Mavio/Networking", isDirectory: true)
        let sources = try sourceFiles(under: networkingDirectory)
            .map { fileURL in
                (
                    fileName: fileURL.lastPathComponent,
                    source: try String(contentsOf: fileURL, encoding: .utf8)
                )
            }
        let source = sources.map(\.source).joined(separator: "\n")
        let spiImportFiles = sources
            .filter { $0.source.contains("@_spi(AuthSessionRefreshLoading)") }
            .map(\.fileName)
            .sorted()

        XCTAssertEqual(spiImportFiles, ["AppAuthSessionCoordinator.swift", "NetworkClient.swift"])
        XCTAssertTrue(try appAuthSessionCoordinatorSource().contains("AuthSessionAccessContextProviding"))
        XCTAssertTrue(try appAuthSessionCoordinatorSource().contains("AuthSessionCurrentAccessTokenProviding"))
        XCTAssertEqual(
            sources.filter { $0.source.contains("TokenRefreshFlightError") }.map(\.fileName),
            ["AppAuthSessionCoordinator.swift"]
        )
        XCTAssertFalse(source.contains("refreshFlight(using:"))
    }

    func testSharedAPIClientRetainsManagedSessionOwner() throws {
        let sessionOwner = try XCTUnwrap(MavioAPIClient.shared.sessionOwner)
        let sessionConfiguration = sessionOwner.configuration

        XCTAssertFalse(sessionConfiguration.httpShouldSetCookies)
        XCTAssertNil(sessionConfiguration.httpCookieStorage)
        XCTAssertEqual(sessionConfiguration.httpCookieAcceptPolicy, .never)
        XCTAssertEqual(sessionConfiguration.requestCachePolicy, .reloadIgnoringLocalCacheData)
        XCTAssertNil(sessionConfiguration.urlCache)
    }

    func testDefaultAPIClientDependenciesUseAppWiringAndManagedSessionOwner() throws {
        let dependencies = MavioAPIClient.Dependencies()

        XCTAssertTrue(dependencies.environmentProvider is AppNetworkEnvironmentProvider)
        XCTAssertTrue(dependencies.authSession is AppAuthSessionCoordinator)
        XCTAssertTrue(dependencies.deviceInfoProvider is AppDeviceInfoProvider)
        XCTAssertTrue(dependencies.logger is NoopNetworkLogger)
        XCTAssertEqual(dependencies.environment.baseURL.host, "testing.api.volosophy.ai")
        XCTAssertEqual(dependencies.environment.baseURL.scheme, "https")
        XCTAssertNil(dependencies.environment.baseURL.port)
        XCTAssertTrue(dependencies.environment.isDebug)

        let client = MavioAPIClient.makeClient(dependencies: dependencies)
        let sessionOwner = try XCTUnwrap(client.sessionOwner)
        defer { sessionOwner.invalidateAndCancel() }

        XCTAssertEqual(client.environment.baseURL, dependencies.environment.baseURL)
        XCTAssertEqual(client.environment.isDebug, dependencies.environment.isDebug)
        XCTAssertTrue(client.authSession is AppAuthSessionCoordinator)
        XCTAssertTrue(client.deviceInfo is AppDeviceInfoProvider)
        XCTAssertTrue(client.logger is NoopNetworkLogger)
        XCTAssertFalse(sessionOwner.configuration.httpShouldSetCookies)
        XCTAssertNil(sessionOwner.configuration.httpCookieStorage)
        XCTAssertEqual(sessionOwner.configuration.httpCookieAcceptPolicy, .never)
    }

    func testDebugInfoPlistContainsNoInsecureTransportException() throws {
        let data = try Data(contentsOf: repositoryRoot().appendingPathComponent("Mavio/Info-Debug.plist"))
        let plist = try XCTUnwrap(
            PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        )
        let transportSecurity = plist["NSAppTransportSecurity"] as? [String: Any]

        XCTAssertNil(transportSecurity?["NSExceptionDomains"])
        XCTAssertNil(transportSecurity?["NSAllowsArbitraryLoads"])
    }

    func testDefaultAPIClientDependenciesLetCoordinatorOwnLoginReset() throws {
        let source = try appNetworkClientSource()
        let factoryBody = try XCTUnwrap(source.staticFunctionBody(named: "makeAppAuthSessionCoordinator"))

        XCTAssertFalse(factoryBody.contains("sessionInvalidationHandler:"))
        XCTAssertFalse(factoryBody.contains("UserCore.shared.setLoginVC()"))
    }

    func testAppAuthSessionCoordinatorUsesStateOnlySessionInvalidationContract() throws {
        let source = try appAuthSessionCoordinatorSource()

        XCTAssertFalse(source.contains("sessionInvalidationHandler"))
        XCTAssertFalse(source.contains("notifySessionInvalidationIfCurrent"))
        XCTAssertFalse(source.contains("beforeSessionInvalidationHandlerForTesting"))
        XCTAssertFalse(source.contains("beforeSetLoginVCForTesting"))
        XCTAssertFalse(source.contains("SessionInvalidationAuthorization"))
    }

    func testDefaultAPIClientSessionInvalidationDrivesLoginRequiredState() async throws {
        await UserCore.shared.clearSession()
        await UserCore.shared.update(token: Token(token: "expired-token", expiresAt: Date(timeIntervalSince1970: 1)))
        let client = MavioAPIClient.makeClient(dependencies: MavioAPIClient.Dependencies())
        defer {
            client.sessionOwner?.invalidateAndCancel()
        }
        let coordinator = try XCTUnwrap(client.authSession as? AppAuthSessionCoordinator)

        await coordinator.handleRefreshFailure()

        let loginRequired = await UserCore.shared.loginRequired()
        XCTAssertTrue(loginRequired)
        await UserCore.shared.clearSession()
    }

    @MainActor
    func testSetLoginVCEmitsLoginRequiredNotification() async throws {
        await UserCore.shared.clearSession()
        let expectation = expectation(description: "login required notification")
        let observer = NotificationCenter.default.addObserver(
            forName: UserCore.loginRequiredNotification,
            object: nil,
            queue: .main
        ) { _ in
            expectation.fulfill()
        }
        defer {
            NotificationCenter.default.removeObserver(observer)
        }

        await UserCore.shared.setLoginVC()

        await fulfillment(of: [expectation], timeout: 1.0)
    }

    @MainActor
    func testUserCoreLoginRequiredStateIsDurableAndClearedByTokenUpdate() async throws {
        await UserCore.shared.clearSession()

        await UserCore.shared.setLoginVC()
        let loginRequiredAfterReset = await UserCore.shared.loginRequired()
        XCTAssertTrue(loginRequiredAfterReset)

        await UserCore.shared.update(token: Token(token: "new-login", expiresAt: Date(timeIntervalSince1970: 4_102_444_800)))
        let loginRequiredAfterUpdate = await UserCore.shared.loginRequired()
        XCTAssertFalse(loginRequiredAfterUpdate)

        await UserCore.shared.clearSession()
    }

    @MainActor
    func testAppSessionViewStateMarksLoginRequiredWhenNotificationArrives() async throws {
        let center = NotificationCenter()
        let userCore = UserCore(
            credentialStore: InMemoryAccountCredentialStore(token: Token(token: "stored"))
        )
        let state = AppSessionViewState(
            notificationCenter: center,
            userCore: userCore,
            loadCurrentUser: { throw URLError(.notConnectedToInternet) }
        )
        await state.waitForInitialLoginRequiredLoadForTesting()

        XCTAssertFalse(state.loginRequired)
        let lifecycleGeneration = await userCore.accountLifecycleGeneration()

        center.post(
            name: UserCore.loginRequiredNotification,
            object: nil,
            userInfo: [
                UserCore.loginRequiredNotificationValueKey: true,
                UserCore.accountLifecycleGenerationNotificationValueKey:
                    lifecycleGeneration
            ]
        )

        await waitForAppSessionViewState(state, toEqual: .loginRequired)
    }

    @MainActor
    func testAppSessionViewStateReadsDurableLoginRequiredStateForLateObservers() async throws {
        let state = AppSessionViewState(
            userCore: UserCore(credentialStore: InMemoryAccountCredentialStore()),
            loadCurrentUser: { throw URLError(.notConnectedToInternet) }
        )
        await state.waitForInitialLoginRequiredLoadForTesting()

        XCTAssertTrue(state.loginRequired)
    }

    @MainActor
    func testAppSessionViewStateDoesNotShowNetworkWiringBeforeDurableLoginStateLoads() async throws {
        let state = AppSessionViewState(
            userCore: UserCore(credentialStore: InMemoryAccountCredentialStore()),
            loadCurrentUser: { throw URLError(.notConnectedToInternet) }
        )

        XCTAssertFalse(state.showsNetworkWiring)
    }

    @MainActor
    func testAppSessionViewStateClearsLoginRequiredWhenTokenIsStored() async throws {
        let userCore = UserCore(credentialStore: InMemoryAccountCredentialStore())
        let state = AppSessionViewState(
            userCore: userCore,
            loadCurrentUser: { throw URLError(.notConnectedToInternet) }
        )
        await state.waitForInitialLoginRequiredLoadForTesting()
        await userCore.update(
            token: Token(
                token: "new-login",
                expiresAt: Date(timeIntervalSince1970: 4_102_444_800)
            )
        )
        state.authenticationFlowCompleted()
        await waitForAppSessionViewState(state, toEqual: .networkWiring)
    }

    @MainActor
    func testAppSessionViewStateRemovesObserverFromInjectedNotificationCenter() async throws {
        final class RecordingNotificationCenter: NotificationCenter {
            private(set) var removedObserverCount = 0

            override func removeObserver(_ observer: Any) {
                removedObserverCount += 1
                super.removeObserver(observer)
            }
        }

        let notificationCenter = RecordingNotificationCenter()
        var state: AppSessionViewState? = AppSessionViewState(
            notificationCenter: notificationCenter,
            userCore: UserCore(credentialStore: InMemoryAccountCredentialStore()),
            loadCurrentUser: { throw URLError(.notConnectedToInternet) }
        )

        XCTAssertEqual(0, notificationCenter.removedObserverCount)

        state = nil

        XCTAssertEqual(1, notificationCenter.removedObserverCount)
    }

    func testContentViewBindsLoginRequiredStateToRenderedBranchContent() {
        let loading = ContentView.content(for: ContentView.branch(for: .loading))
        let loginRequired = ContentView.content(for: ContentView.branch(for: .loginRequired))
        let networkWiring = ContentView.content(for: ContentView.branch(for: .networkWiring))

        XCTAssertEqual(loading.accessibilityIdentifier, "session-state-loading")
        XCTAssertNil(loading.title)
        XCTAssertNil(loading.subtitle)
        XCTAssertEqual(loginRequired.accessibilityIdentifier, "session-state-login-required")
        XCTAssertEqual(loginRequired.title, "Mavio")
        XCTAssertEqual(loginRequired.subtitle, "Login required")
        XCTAssertEqual(networkWiring.accessibilityIdentifier, "session-state-network-wiring")
        XCTAssertEqual(networkWiring.title, "Mavio")
        XCTAssertEqual(networkWiring.subtitle, "MavioNetwork wiring host")
    }

    func testContentViewBranchMappingUsesSessionDisplayState() {
        XCTAssertEqual(ContentView.branch(for: .loading), .loading)
        XCTAssertEqual(ContentView.branch(for: .loginRequired), .loginRequired)
        XCTAssertEqual(ContentView.branch(for: .networkWiring), .networkWiring)
    }

    @MainActor
    func testContentViewBodyUsesSessionStateToSelectRenderedBranch() async throws {
        let userCore = UserCore(credentialStore: InMemoryAccountCredentialStore())
        let state = AppSessionViewState(
            userCore: userCore,
            loadCurrentUser: { throw URLError(.notConnectedToInternet) }
        )
        var renderedBranches: [ContentView.Branch] = []
        let host = UIHostingController(
            rootView: ContentView(sessionState: state) { branch in
                renderedBranches.append(branch)
            }
        )
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer {
            window.isHidden = true
            window.rootViewController = nil
            host.view.removeFromSuperview()
        }

        host.loadViewIfNeeded()
        host.view.frame = CGRect(x: 0, y: 0, width: 320, height: 480)

        await waitForAppSessionViewState(state, toEqual: .loginRequired)
        await waitForRenderedBranch(.loginRequired, in: { renderedBranches.last })

        await userCore.update(
            token: Token(
                token: "rendered-session",
                expiresAt: Date(timeIntervalSince1970: 4_102_444_800)
            )
        )
        state.authenticationFlowCompleted()
        await waitForAppSessionViewState(state, toEqual: .networkWiring)
        await waitForRenderedBranch(.networkWiring, in: { renderedBranches.last })

        XCTAssertEqual(Array(renderedBranches.suffix(2)), [.loginRequired, .networkWiring])
    }

    func testAPIClientDependenciesPreserveExplicitAppNetworkLogger() throws {
        let dependencies = MavioAPIClient.Dependencies(logger: AppNetworkLogger())

        XCTAssertTrue(dependencies.logger is AppNetworkLogger)

        let client = MavioAPIClient.makeClient(dependencies: dependencies)
        let sessionOwner = try XCTUnwrap(client.sessionOwner)
        defer { sessionOwner.invalidateAndCancel() }

        XCTAssertTrue(client.logger is AppNetworkLogger)
    }

    func testAppNetworkEnvironmentProviderUsesStoredValidatedEnvironment() throws {
        let source = try appNetworkEnvironmentProviderSource()

        XCTAssertTrue(source.matches(#"let\s+environment\s*:\s*MavioNetwork\.NetworkEnvironment"#))
        XCTAssertFalse(source.contains("try! MavioNetwork.NetworkEnvironment"))
        XCTAssertFalse(source.contains("URL(string: baseURLString)!"))
    }

    func testAppDeviceInfoProviderCapturesDocumentedImmutableDeviceValues() throws {
        let source = try appDeviceInfoProviderSource()
        let defaultConstructionSource = source.components(separatedBy: "@MainActor").first ?? source
        let defaultProvider = AppDeviceInfoProvider()
        let expectedVersion = ProcessInfo.processInfo.operatingSystemVersion
        let expectedPlatformVersion = [
            expectedVersion.majorVersion,
            expectedVersion.minorVersion,
            expectedVersion.patchVersion
        ].map(String.init).joined(separator: ".")

        XCTAssertTrue(source.matches(#"let\s+appCode\s*:\s*String"#))
        XCTAssertTrue(source.matches(#"let\s+appVersion\s*:\s*String"#))
        XCTAssertTrue(source.matches(#"let\s+appPlatform\s*:\s*String"#))
        XCTAssertTrue(source.matches(#"let\s+appPlatformVersion\s*:\s*String"#))
        XCTAssertFalse(defaultProvider.appCode.isEmpty)
        XCTAssertFalse(defaultProvider.appVersion.isEmpty)
        XCTAssertTrue(["iPad", "iPhone", "iPod", "iOS"].contains(defaultProvider.appPlatform))
        XCTAssertEqual(defaultProvider.appPlatformVersion, expectedPlatformVersion)
        XCTAssertFalse(
            source.matches(#"public\s+var\s+(?:appPlatform|appPlatformVersion)\s*:\s*String\s*\{[\s\S]*UIDevice\.current"#),
            "AppDeviceInfoProvider request preparation must read immutable stored values, not UIDevice.current computed properties"
        )
        XCTAssertFalse(
            source.matches(#"(?:appPlatform|appPlatformVersion)\s*:\s*String\s*=\s*"unknown""#),
            "AppDeviceInfoProvider default production values must not send unknown platform values"
        )
        XCTAssertFalse(
            defaultConstructionSource.matches(#"public\s+init\s*\((?:(?!\)\s*\{)[\s\S])*UIDevice\.current"#),
            "AppDeviceInfoProvider default initializer arguments must not read UIDevice.current from arbitrary executors"
        )
        XCTAssertFalse(
            defaultConstructionSource.matches(#"public\s+init\s*\(\s*\)\s*\{[\s\S]*UIDevice\.current"#),
            "AppDeviceInfoProvider default initializer body must not read UIDevice.current from arbitrary executors"
        )
        XCTAssertFalse(
            source.contains("UIDevice.current"),
            "AppDeviceInfoProvider must use one non-main-actor device-info semantics path"
        )
        XCTAssertFalse(
            source.contains("@MainActor"),
            "AppDeviceInfoProvider must not require main actor construction for default app networking dependencies"
        )
        XCTAssertTrue(
            source.contains("operatingSystemVersion"),
            "AppDeviceInfoProvider should capture a stable numeric platform version"
        )
        XCTAssertTrue(
            source.contains("init(bundle: Bundle)"),
            "AppDeviceInfoProvider should keep bundle injection for deterministic tests"
        )
    }

    func testAppNetworkingImplementationTypesAreNotPublic() throws {
        let sourceByType = [
            "AppAuthSessionCoordinatorError": try appAuthSessionCoordinatorSource(),
            "AppAuthSessionCoordinator": try appAuthSessionCoordinatorSource(),
            "AppDeviceInfoProvider": try appDeviceInfoProviderSource(),
            "NetworkEnvironmentProviding": try appNetworkEnvironmentProviderSource(),
            "AppNetworkEnvironmentProvider": try appNetworkEnvironmentProviderSource(),
            "AppNetworkLogger": try appNetworkLoggerSource(),
            "UserCore": try userCoreSource()
        ]

        for (typeName, source) in sourceByType {
            XCTAssertFalse(
                source.matches(#"public\s+(?:struct|actor|enum|protocol)\s+\#(typeName)\b"#),
                "\(typeName) is app-local networking implementation and must not be public."
            )
        }

        let apiClientSource = try appNetworkClientSource()
        XCTAssertTrue(
            apiClientSource.matches(#"public\s+enum\s+MavioAPIClient\b"#),
            "MavioAPIClient is the app networking facade and should remain public."
        )
    }

    func testAppNetworkLoggerConsumesObservationEvents() {
        let logger = AppNetworkLogger(subsystem: "com.mavio.green.tests", category: "network-observation")
        let event = NetworkObservationEvent(
            kind: .failure,
            requestID: "request-1",
            attempt: 1,
            request: NetworkRequestObservation(
                method: "GET",
                url: URLObservation(
                    scheme: "https",
                    host: "api.mavio.test",
                    port: nil,
                    pathSegmentCount: 2,
                    queryItemCount: 1,
                    hasFragment: false
                )
            ),
            response: NetworkResponseObservation(statusCode: HTTPStatusCode.internalServerError.rawValue),
            failure: NetworkFailureObservation(
                category: "request_failed:URLError",
                diagnosticSummary: "category=requestFailed underlying=URLError urlErrorCode=timedOut"
            ),
            durationMilliseconds: 12.5,
            message: "refresh_flight_id=test"
        )

        logger.log(event)
    }

    func testAppNetworkLoggerUsesSanitizedObservationText() throws {
        let source = try appNetworkLoggerSource()

        XCTAssertTrue(
            source.contains("let sanitized = Self.formattedText(for: event)"),
            "AppNetworkLogger must route all OSLog text through its centralized sanitized formatter"
        )
        XCTAssertTrue(
            source.contains("String(describing: event)"),
            "AppNetworkLogger formatter must use NetworkObservationEvent.description sanitizer"
        )
        XCTAssertTrue(
            source.matches(#"network_event=\\\(sanitized,\s*privacy:\s*\.private\)"#),
            "AppNetworkLogger must log sanitized observation text as a private OSLog payload"
        )
        XCTAssertFalse(
            source.contains("event.failure?.diagnosticSummary ?? \"\""),
            "AppNetworkLogger must not read raw diagnosticSummary into OSLog interpolation"
        )
        XCTAssertFalse(
            source.contains("event.message ?? \"\""),
            "AppNetworkLogger must not read raw event.message into OSLog interpolation"
        )
    }

    func testAppNetworkLoggerFormatsSanitizedObservationTextWithoutRawSensitiveFields() {
        let event = NetworkObservationEvent(
            kind: .failure,
            requestID: "request\nsecret",
            attempt: 1,
            request: NetworkRequestObservation(
                method: "GET",
                url: URLObservation(
                    scheme: "https",
                    host: "api.mavio.test",
                    port: nil,
                    pathSegmentCount: 2,
                    queryItemCount: 1,
                    hasFragment: false
                )
            ),
            response: NetworkResponseObservation(statusCode: HTTPStatusCode.internalServerError.rawValue),
            failure: NetworkFailureObservation(
                category: "request_failed",
                diagnosticSummary: "failed_url=https://api.mavio.test/users/private?token=secret-token&safe=value"
            ),
            durationMilliseconds: 12.5,
            message: "refresh url https://api.mavio.test/path?session=secret"
        )

        let text = AppNetworkLogger.formattedText(for: event)

        XCTAssertTrue(text.contains("diagnostic=failed_url=https://api.mavio.test"))
        XCTAssertTrue(text.contains("message=refresh_url_https://api.mavio.test"))
        XCTAssertFalse(text.contains("/users/private"))
        XCTAssertFalse(text.contains("token=secret-token"))
        XCTAssertFalse(text.contains("session=secret"))
        XCTAssertFalse(text.contains("\n"))
    }

    func testAPIClientWiringDoesNotAutoEnableDebugProxyTrust() throws {
        let source = try appNetworkClientSource()

        XCTAssertFalse(
            source.contains("isDebugMode:"),
            "App wiring must not convert environment.isDebug into automatic insecure proxy trust"
        )
        XCTAssertFalse(
            source.contains("private static var isDebugMode"),
            "Debug proxy opt-in should be explicit delegate injection, not hidden global state"
        )
    }

    func testFactoryProducedClientRefreshFailureThrowsAfterCallingRefreshFailureHandler() async throws {
        let authSession = RefreshFailureTrackingAuthSession(
            currentAccessToken: "expired-token",
            isAccessTokenNearlyExpired: true,
            refreshError: NetworkError.unauthorized(nil, data: Data())
        )
        let dependencies = MavioAPIClient.Dependencies(
            environmentProvider: StaticNetworkEnvironmentProvider(
                environment: try NetworkEnvironment(
                    baseURL: URL(string: "https://api.mavio.test")!,
                    isDebug: false
                )
            ),
            deviceInfoProvider: StaticDeviceInfoProvider(
                appCode: "com.mavio.test",
                appVersion: "1.0",
                appPlatform: "iPhone",
                appPlatformVersion: "26.0.0"
            ),
            authSession: authSession,
            logger: NoopNetworkLogger(),
            managedSession: MavioAPIClient.createCustomSession()
        )
        let client = MavioAPIClient.makeClient(dependencies: dependencies)
        let sessionOwner = try XCTUnwrap(client.sessionOwner)
        defer { sessionOwner.invalidateAndCancel() }

        do {
            _ = try await client.refreshTokenIfNeeded()
            XCTFail("Expected refresh failure")
        } catch NetworkError.unauthorized {
        } catch {
            XCTFail("Expected unauthorized, got \(error)")
        }

        let state = await authSession.state
        XCTAssertGreaterThan(state.loadCallCount, 0)
        XCTAssertEqual(state.handleRefreshFailureCallCount, 1)
        XCTAssertEqual(state.currentAccessTokenCallCount, 0)
        XCTAssertTrue(client.sessionOwner === sessionOwner)
    }

    func testFactoryProducedRefreshClientBorrowsMainManagedSession() throws {
        let source = try appNetworkClientSource()

        XCTAssertTrue(source.contains("managedSessionOwnership: resolvedManagedSessionOwnership"))
        XCTAssertTrue(source.contains("sessionOwnership: .borrowed"))
    }

    @available(macOS, deprecated: 10.15)
    func testAppFactoryClientCloseInvalidatesAppCreatedManagedSession() throws {
        let recordingSession = AppRecordingURLSession()
        var factoryConfiguration: SessionConfiguration?
        let dependencies = MavioAPIClient.Dependencies(
            authSession: StaticAuthSession(token: "test-token"),
            managedSessionFactory: { configuration in
                factoryConfiguration = configuration
                return ManagedURLSession(urlSession: recordingSession)
            }
        )
        let client = MavioAPIClient.makeClient(dependencies: dependencies)

        client.close()
        client.close()

        XCTAssertNotNil(factoryConfiguration)
        XCTAssertEqual(recordingSession.invalidateAndCancelCallCount, 1)
        XCTAssertEqual(recordingSession.finishTasksAndInvalidateCallCount, 0)
        guard case .owned = dependencies.managedSessionOwnership else {
            XCTFail("App-created managed sessions must default to owned ownership")
            return
        }
    }

    @available(macOS, deprecated: 10.15)
    func testAppAuthSessionCoordinatorCloseDoesNotInvalidateMainClientOwnedSession() throws {
        let recordingSession = AppRecordingURLSession()
        let dependencies = MavioAPIClient.Dependencies(
            managedSessionFactory: { _ in
                ManagedURLSession(urlSession: recordingSession)
            }
        )
        let coordinator = try XCTUnwrap(dependencies.authSession as? AppAuthSessionCoordinator)

        coordinator.close()

        XCTAssertEqual(recordingSession.invalidateAndCancelCallCount, 0)
        XCTAssertEqual(recordingSession.finishTasksAndInvalidateCallCount, 0)
    }

    @available(macOS, deprecated: 10.15)
    func testAppFactoryDefaultAuthSessionCloseInvalidatesAppCreatedManagedSessionOnce() throws {
        let recordingSession = AppRecordingURLSession()
        let dependencies = MavioAPIClient.Dependencies(
            managedSessionFactory: { _ in
                ManagedURLSession(urlSession: recordingSession)
            }
        )
        let client = MavioAPIClient.makeClient(dependencies: dependencies)

        client.close()
        client.close()

        XCTAssertEqual(recordingSession.invalidateAndCancelCallCount, 1)
        XCTAssertEqual(recordingSession.finishTasksAndInvalidateCallCount, 0)
    }

    @available(macOS, deprecated: 10.15)
    func testAppFactoryClientCloseDoesNotInvalidateBorrowedManagedSession() throws {
        let recordingSession = AppRecordingURLSession()
        let managedSession = ManagedURLSession(urlSession: recordingSession)
        let dependencies = MavioAPIClient.Dependencies(
            authSession: StaticAuthSession(token: "test-token"),
            managedSession: managedSession
        )
        let client = MavioAPIClient.makeClient(dependencies: dependencies)

        client.close()

        XCTAssertEqual(recordingSession.invalidateAndCancelCallCount, 0)
        XCTAssertEqual(recordingSession.finishTasksAndInvalidateCallCount, 0)
        guard case .borrowed = dependencies.managedSessionOwnership else {
            XCTFail("Caller-supplied managed sessions must default to borrowed ownership")
            return
        }
    }

    func testFactoryProducedClientRefreshUsesFactoryDependencies() async throws {
        FactoryRefreshURLProtocol.state.reset()
        await UserCore.shared.update(token: Token(
            token: "expired-token",
            expiresAt: Date().addingTimeInterval(-3600)
        ))

        let managedSession = URLSessionNetworkSession.makeCustomSession { configuration in
            configuration.protocolClasses = [FactoryRefreshURLProtocol.self]
        }
        let dependencies = MavioAPIClient.Dependencies(
            environmentProvider: StaticNetworkEnvironmentProvider(
                environment: try NetworkEnvironment(
                    baseURL: URL(string: "https://refresh.custom.test/api")!,
                    isDebug: false
                )
            ),
            deviceInfoProvider: StaticDeviceInfoProvider(
                appCode: "com.mavio.test",
                appVersion: "1.0",
                appPlatform: "iPhone",
                appPlatformVersion: "26.0.0"
            ),
            logger: NoopNetworkLogger(),
            managedSession: managedSession
        )
        let client = MavioAPIClient.makeClient(dependencies: dependencies)
        let sessionOwner = try XCTUnwrap(client.sessionOwner)
        defer { sessionOwner.invalidateAndCancel() }

        do {
            let token = try await client.refreshTokenIfNeeded()

            XCTAssertEqual(token, "factory-refresh-token")
            XCTAssertEqual(FactoryRefreshURLProtocol.state.loadedURLs.map(\.absoluteString), [
                "https://refresh.custom.test/api/sessions/current/refresh"
            ])
            XCTAssertEqual(FactoryRefreshURLProtocol.state.authorizationHeaders, [
                "Bearer expired-token"
            ])
            let storedToken = await UserCore.shared.currentToken()?.token
            XCTAssertEqual(storedToken, "factory-refresh-token")
            await UserCore.shared.clearSession()
        } catch {
            await UserCore.shared.clearSession()
            throw error
        }
    }

    func testFactoryProducedRefreshClientFailureDoesNotClearNewerLoginGeneration() async throws {
        FactoryRefreshFailureURLProtocol.state.reset()
        let userCore = UserCore.shared
        await userCore.clearSession()
        await userCore.update(token: Token(
            token: "expired-token",
            expiresAt: Date().addingTimeInterval(-3600)
        ))

        let managedSession = URLSessionNetworkSession.makeCustomSession { configuration in
            configuration.protocolClasses = [FactoryRefreshFailureURLProtocol.self]
        }
        let dependencies = MavioAPIClient.Dependencies(
            environmentProvider: StaticNetworkEnvironmentProvider(
                environment: try NetworkEnvironment(
                    baseURL: URL(string: "https://refresh-failure.custom.test/api")!,
                    isDebug: false
                )
            ),
            deviceInfoProvider: StaticDeviceInfoProvider(
                appCode: "com.mavio.test",
                appVersion: "1.0",
                appPlatform: "iPhone",
                appPlatformVersion: "26.0.0"
            ),
            logger: NoopNetworkLogger(),
            managedSession: managedSession
        )
        let client = MavioAPIClient.makeClient(dependencies: dependencies)
        let sessionOwner = try XCTUnwrap(client.sessionOwner)
        defer { sessionOwner.invalidateAndCancel() }

        do {
            do {
                _ = try await client.refreshTokenIfNeeded()
                XCTFail("Expected refresh failure")
            } catch NetworkError.unauthorized {
            } catch {
                XCTFail("Expected unauthorized, got \(error)")
            }

            let storedToken = await userCore.currentToken()?.token
            let loginRequired = await userCore.loginRequired()
            XCTAssertEqual(storedToken, "newer-token")
            XCTAssertFalse(loginRequired)
            await userCore.clearSession()
        } catch {
            await userCore.clearSession()
            throw error
        }
    }

    func testFactoryProducedRefreshClientTerminalFailureMarksLoginRequiredAndCancelsRetiredCaller() async throws {
        FactoryRefreshTerminalFailureURLProtocol.state.reset()
        let userCore = UserCore.shared
        await userCore.clearSession()
        await userCore.update(token: Token(
            token: "expired-token",
            expiresAt: Date().addingTimeInterval(-3600)
        ))

        let managedSession = URLSessionNetworkSession.makeCustomSession { configuration in
            configuration.protocolClasses = [FactoryRefreshTerminalFailureURLProtocol.self]
        }
        let dependencies = MavioAPIClient.Dependencies(
            environmentProvider: StaticNetworkEnvironmentProvider(
                environment: try NetworkEnvironment(
                    baseURL: URL(string: "https://refresh-terminal-failure.custom.test/api")!,
                    isDebug: false
                )
            ),
            deviceInfoProvider: StaticDeviceInfoProvider(
                appCode: "com.mavio.test",
                appVersion: "1.0",
                appPlatform: "iPhone",
                appPlatformVersion: "26.0.0"
            ),
            logger: NoopNetworkLogger(),
            managedSession: managedSession
        )
        let client = MavioAPIClient.makeClient(dependencies: dependencies)
        let sessionOwner = try XCTUnwrap(client.sessionOwner)
        defer { sessionOwner.invalidateAndCancel() }

        do {
            _ = try await client.refreshTokenIfNeeded()
            XCTFail("Expected refresh failure")
        } catch is CancellationError {
        } catch {
            await userCore.clearSession()
            XCTFail("Expected CancellationError, got \(error)")
            return
        }

        let storedToken = await userCore.currentToken()
        let loginRequired = await userCore.loginRequired()
        XCTAssertNil(storedToken)
        XCTAssertTrue(loginRequired)
        XCTAssertEqual(FactoryRefreshTerminalFailureURLProtocol.state.loadedURLs.map(\.absoluteString), [
            "https://refresh-terminal-failure.custom.test/api/sessions/current/refresh"
        ])
        await userCore.clearSession()
    }

    func testFactoryProducedClientMissingProtectedTokenReturnsInvalidRequestBeforeTransport() async throws {
        FactoryRefreshURLProtocol.state.reset()
        let userCore = UserCore.shared
        await userCore.clearSession()
        let managedSession = URLSessionNetworkSession.makeCustomSession { configuration in
            configuration.protocolClasses = [FactoryRefreshURLProtocol.self]
        }
        let dependencies = MavioAPIClient.Dependencies(
            environmentProvider: StaticNetworkEnvironmentProvider(
                environment: try NetworkEnvironment(
                    baseURL: URL(string: "https://refresh.custom.test/api")!,
                    isDebug: false
                )
            ),
            deviceInfoProvider: StaticDeviceInfoProvider(
                appCode: "com.mavio.test",
                appVersion: "1.0",
                appPlatform: "iPhone",
                appPlatformVersion: "26.0.0"
            ),
            logger: NoopNetworkLogger(),
            managedSession: managedSession
        )
        let client = MavioAPIClient.makeClient(dependencies: dependencies)
        defer { client.close() }
        let endpoint = Endpoint<Data>(
            destination: .mavio(
                path: try MavioPath.dynamic("/protected-resource"),
                auth: .refreshable
            ),
            method: .get,
            responseDecoder: .rawData
        )

        do {
            _ = try await client.send(endpoint)
            XCTFail("Expected missing-token invalidRequest")
        } catch NetworkError.invalidRequest(let reason) {
            XCTAssertTrue(reason.contains("current access token"))
        } catch {
            XCTFail("Expected invalidRequest, got \(error)")
        }

        let snapshot = await userCore.currentTokenSnapshot()
        XCTAssertNil(snapshot.token)
        XCTAssertTrue(snapshot.loginRequired)
        XCTAssertTrue(FactoryRefreshURLProtocol.state.loadedURLs.isEmpty)
        await userCore.clearSession()
    }

    func testAppAuthSessionCoordinatorDoesNotReturnStaleTokenWhenLoginRequired() async throws {
        await UserCore.shared.clearSession()
        await UserCore.shared.update(token: Token(
            token: "stale-token",
            expiresAt: Date().addingTimeInterval(3600)
        ))
        await UserCore.shared.setLoginVC()
        let dependencies = MavioAPIClient.Dependencies(
            environmentProvider: StaticNetworkEnvironmentProvider(
                environment: try NetworkEnvironment(
                    baseURL: URL(string: "https://api.mavio.test")!,
                    isDebug: false
                )
            ),
            deviceInfoProvider: StaticDeviceInfoProvider(
                appCode: "com.mavio.test",
                appVersion: "1.0",
                appPlatform: "iPhone",
                appPlatformVersion: "26.0.0"
            ),
            logger: NoopNetworkLogger(),
            managedSession: MavioAPIClient.createCustomSession()
        )
        let coordinator = try XCTUnwrap(dependencies.authSession as? AppAuthSessionCoordinator)

        do {
            _ = try await coordinator.currentAccessTokenContext()
            XCTFail("Expected missing token while login is required")
        } catch NetworkError.invalidRequest(let reason) {
            XCTAssertTrue(reason.contains("current access token"))
        } catch {
            XCTFail("Expected invalidRequest, got \(error)")
        }

        await UserCore.shared.clearSession()
    }

    func testUserCoreTerminalSessionClearRequiresLoginUntilNewTokenStored() async throws {
        await UserCore.shared.clearSession()
        await UserCore.shared.update(token: Token(token: "session-token"))

        await UserCore.shared.clearSessionAndRequireLogin()

        let token = await UserCore.shared.currentToken()
        let loginRequired = await UserCore.shared.loginRequired()
        XCTAssertNil(token)
        XCTAssertTrue(loginRequired)

        await UserCore.shared.update(token: Token(token: "fresh-session-token"))
        let loginRequiredAfterUpdate = await UserCore.shared.loginRequired()
        XCTAssertFalse(loginRequiredAfterUpdate)
        await UserCore.shared.clearSession()
    }

    func testUserCoreLoginRequiredResetRejectsStaleRefreshCommitGeneration() async throws {
        await UserCore.shared.clearSession()
        await UserCore.shared.update(token: Token(token: "old-session-token"))
        let staleGeneration = await UserCore.shared.sessionGeneration()

        await UserCore.shared.setLoginVC()
        let didCommit = await UserCore.shared.updateTokenIfSessionGeneration(
            token: Token(token: "stale-refresh-token"),
            expectedGeneration: staleGeneration
        )

        XCTAssertFalse(didCommit)
        let currentToken = await UserCore.shared.currentToken()
        let loginRequired = await UserCore.shared.loginRequired()
        XCTAssertNil(currentToken)
        XCTAssertTrue(loginRequired)
        await UserCore.shared.clearSession()
    }

    func testAppAPIClientCommitAuthSessionRequiresCurrentSessionGeneration() async throws {
        let userCore = UserCore()
        let coordinator = makeFacadeTestCoordinator(userCore: userCore)
        let commitGeneration = await MavioAPIClient.beginAuthSessionCommit(using: coordinator)
        let jwt = jwtDetail(token: "seeded-token", expiresAtUnixSeconds: 4_102_444_800)
        let expectedToken = Token(token: "seeded-token", expiresAt: jwt.expiresAtDate)

        let didCommit = await MavioAPIClient.commitAuthSession(
            jwt,
            expectedSessionGeneration: commitGeneration,
            using: coordinator
        )

        let storedToken = await userCore.currentToken()
        XCTAssertTrue(didCommit)
        XCTAssertEqual(storedToken, expectedToken)
    }

    func testBeginAuthSessionCommitRetiresCurrentAccountBeforeLoginStarts() async throws {
        let userCore = UserCore()
        let coordinator = makeFacadeTestCoordinator(userCore: userCore)
        await userCore.update(token: Token(token: "old-session-token"))
        await userCore.update(user: User(id: "old-user"))
        let generationBeforeRetirement = await userCore.sessionGeneration()

        let commitGeneration = await MavioAPIClient.beginAuthSessionCommit(using: coordinator)

        let currentToken = await userCore.currentToken()
        let currentUser = await userCore.currentUser()
        let loginRequired = await userCore.loginRequired()

        XCTAssertEqual(commitGeneration, generationBeforeRetirement + 1)
        XCTAssertNil(currentToken)
        XCTAssertNil(currentUser)
        XCTAssertTrue(loginRequired)

        // A failed login has no commit call and must not restore the retired account.
        let tokenAfterFailedLogin = await userCore.currentToken()
        let loginRequiredAfterFailedLogin = await userCore.loginRequired()
        XCTAssertNil(tokenAfterFailedLogin)
        XCTAssertTrue(loginRequiredAfterFailedLogin)
    }

    func testBeginAuthSessionCommitCancelsOldLeaseAndRotatesOnlyRefreshScope() async throws {
        let userCore = UserCore(credentialStore: InMemoryAccountCredentialStore())
        await userCore.clearSession()
        await userCore.update(token: Token(token: "old-session-token"))
        let refreshCoordinator = TokenRefreshCoordinator()
        let coordinator = AppAuthSessionCoordinator(
            userCore: userCore,
            refreshCoordinator: refreshCoordinator
        ) {
            jwtDetail(token: "refreshed-token", expiresAtUnixSeconds: 4_102_444_800)
        }
        let oldRefreshScope = try appAuthSessionRefreshFlightObserver(for: coordinator)
        let oldLease = try coordinator.acquireNetworkRequestEpochLease()

        let commitGeneration = try await coordinator.beginAuthSessionCommit()

        XCTAssertThrowsError(try oldLease.checkActive()) { error in
            XCTAssertTrue(error is CancellationError, "Expected CancellationError, got \(error)")
        }
        let newLease = try coordinator.acquireNetworkRequestEpochLease()
        defer { newLease.finish() }
        let newRefreshScope = try appAuthSessionRefreshFlightObserver(for: coordinator)
        XCTAssertEqual(newLease.epoch.rawValue, 1)
        XCTAssertTrue(oldRefreshScope.coordinator === newRefreshScope.coordinator)
        XCTAssertNotEqual(oldRefreshScope.scope, newRefreshScope.scope)

        let didCommit = await coordinator.commitAuthSession(
            jwtDetail(token: "new-login-token", expiresAtUnixSeconds: 4_102_444_800),
            expectedSessionGeneration: commitGeneration
        )
        XCTAssertTrue(didCommit)
        let refreshed = try await coordinator.accessToken(policy: .forceRefresh)
        XCTAssertEqual(refreshed.accessToken, "refreshed-token")
        await userCore.clearSession()
    }

    func testBeginAuthSessionCommitClosesActiveRefreshScopeBeforeOpeningNextEpoch() async throws {
        let userCore = UserCore.shared
        await userCore.clearSession()
        await userCore.update(token: Token(token: "old-session-token"))
        let loaderStarted = AsyncGate()
        let coordinator = AppAuthSessionCoordinator(userCore: userCore) {
            await loaderStarted.open()
            try await Task.sleep(nanoseconds: 30_000_000_000)
            return jwtDetail(token: "unexpected-refresh", expiresAtUnixSeconds: 4_102_444_800)
        }
        let oldScope = try appAuthSessionRefreshFlightObserver(for: coordinator)
        let refresh = Task {
            try await oldScope.session.accessToken(policy: .forceRefresh)
        }
        await loaderStarted.wait()
        try await waitForAppAuthRefreshWaiterCount(oldScope, expectedCount: 1)

        _ = try await coordinator.beginAuthSessionCommit()

        await XCTAssertThrowsErrorAsync({
            _ = try await refresh.value
        }) { error in
            XCTAssertTrue(error is CancellationError, "Expected CancellationError, got \(error)")
        }
        let oldWaiterCount = await oldScope.coordinator.activeWaiterCount(for: oldScope.scope)
        XCTAssertEqual(oldWaiterCount, 0)
        let nextLease = try coordinator.acquireNetworkRequestEpochLease()
        XCTAssertEqual(nextLease.epoch.rawValue, 1)
        nextLease.finish()
        await userCore.clearSession()
    }

    func testRefreshLoadStartedInRetiredEpochCannotStageIntoNextEpoch() async throws {
        let userCore = UserCore()
        await userCore.clearSession()
        await userCore.update(token: Token(token: "account-a-token"))
        let loaderStarted = AsyncGate()
        let releaseLoader = AsyncGate()
        let coordinator = AppAuthSessionCoordinator(userCore: userCore) {
            await loaderStarted.open()
            await releaseLoader.wait()
            return jwtDetail(token: "stale-refresh-token", expiresAtUnixSeconds: 4_102_444_800)
        }
        let staleLoad = Task {
            try await coordinator.loadRefreshedSession()
        }
        await loaderStarted.wait()

        let loginGeneration = try await coordinator.beginAuthSessionCommit()
        let didCommit = await coordinator.commitAuthSession(
            jwtDetail(token: "account-b-token", expiresAtUnixSeconds: 4_102_444_800),
            expectedSessionGeneration: loginGeneration
        )
        XCTAssertTrue(didCommit)
        await releaseLoader.open()

        await XCTAssertThrowsErrorAsync({
            _ = try await staleLoad.value
        }) { error in
            XCTAssertTrue(error is CancellationError, "Expected CancellationError, got \(error)")
        }
        let storedToken = await userCore.currentToken()?.token
        XCTAssertEqual(storedToken, "account-b-token")
        await userCore.clearSession()
    }

    func testRetiredRefreshScopeCommitCannotOverwriteNewLogin() async throws {
        let userCore = UserCore(credentialStore: InMemoryAccountCredentialStore())
        await userCore.clearSession()
        await userCore.update(token: Token(token: "account-a-token"))
        let coordinator = AppAuthSessionCoordinator(userCore: userCore) {
            jwtDetail(token: "stale-refresh-token", expiresAtUnixSeconds: 4_102_444_800)
        }
        let retiredScope = try appAuthSessionRefreshFlightObserver(for: coordinator)
        let staleRefresh = try await retiredScope.session.loadRefreshedSession()

        let loginGeneration = try await coordinator.beginAuthSessionCommit()
        let didCommit = await coordinator.commitAuthSession(
            jwtDetail(token: "account-b-token", expiresAtUnixSeconds: 4_102_444_800),
            expectedSessionGeneration: loginGeneration
        )
        XCTAssertTrue(didCommit)

        await XCTAssertThrowsErrorAsync({
            try await retiredScope.session.commitRefreshedSession(staleRefresh)
        }) { _ in }
        let storedToken = await userCore.currentToken()?.token
        let loginRequired = await userCore.loginRequired()
        XCTAssertEqual(storedToken, "account-b-token")
        XCTAssertFalse(loginRequired)
        await userCore.clearSession()
    }

    func testRetiredRefreshScopeDiscardCannotRemoveCurrentEpochRefresh() async throws {
        let userCore = UserCore()
        await userCore.clearSession()
        await userCore.update(token: Token(token: "account-a-token"))
        let loader = QueuedTokenRefreshLoader(tokens: [
            jwtDetail(token: "stale-refresh-token", expiresAtUnixSeconds: 4_102_444_800),
            jwtDetail(token: "current-refresh-token", expiresAtUnixSeconds: 4_102_444_800)
        ])
        let coordinator = AppAuthSessionCoordinator(userCore: userCore) {
            try await loader.load()
        }
        let retiredScope = try appAuthSessionRefreshFlightObserver(for: coordinator)
        let staleRefresh = try await retiredScope.session.loadRefreshedSession()

        let loginGeneration = try await coordinator.beginAuthSessionCommit()
        let didCommit = await coordinator.commitAuthSession(
            jwtDetail(token: "account-b-token", expiresAtUnixSeconds: 4_102_444_800),
            expectedSessionGeneration: loginGeneration
        )
        XCTAssertTrue(didCommit)
        let currentScope = try appAuthSessionRefreshFlightObserver(for: coordinator)
        let currentRefresh = try await currentScope.session.loadRefreshedSession()

        await retiredScope.session.discardLoadedSession(staleRefresh)
        try await currentScope.session.commitRefreshedSession(currentRefresh)

        let storedToken = await userCore.currentToken()?.token
        let loginRequired = await userCore.loginRequired()
        XCTAssertEqual(storedToken, "current-refresh-token")
        XCTAssertFalse(loginRequired)
        await userCore.clearSession()
    }

    func testSameEpochRefreshAdvancesGenerationWithoutRotatingEpoch() async throws {
        let userCore = UserCore.shared
        await userCore.clearSession()
        await userCore.update(token: Token(token: "current-token"))
        let generationBeforeRefresh = await userCore.sessionGeneration()
        let coordinator = AppAuthSessionCoordinator(userCore: userCore) {
            jwtDetail(token: "refreshed-token", expiresAtUnixSeconds: 4_102_444_800)
        }
        let requestLease = try coordinator.acquireNetworkRequestEpochLease()

        let refreshed = try await coordinator.accessToken(policy: .forceRefresh)

        XCTAssertNoThrow(try requestLease.checkActive())
        let nextLease = try coordinator.acquireNetworkRequestEpochLease()
        defer {
            requestLease.finish()
            nextLease.finish()
        }
        let generationAfterRefresh = await userCore.sessionGeneration()
        XCTAssertEqual(refreshed.accessToken, "refreshed-token")
        XCTAssertEqual(requestLease.epoch.rawValue, 0)
        XCTAssertEqual(nextLease.epoch.rawValue, 0)
        XCTAssertEqual(generationAfterRefresh, generationBeforeRefresh + 1)
        await userCore.clearSession()
    }

    func testAppAPIClientCommitAuthSessionRejectsStaleLoginAfterLoginRequired() async throws {
        let userCore = UserCore()
        let coordinator = makeFacadeTestCoordinator(userCore: userCore)
        let staleCommitGeneration = await MavioAPIClient.beginAuthSessionCommit(using: coordinator)
        let jwt = jwtDetail(token: "stale-login-token", expiresAtUnixSeconds: 4_102_444_800)

        await userCore.setLoginVC()
        let didCommit = await MavioAPIClient.commitAuthSession(
            jwt,
            expectedSessionGeneration: staleCommitGeneration,
            using: coordinator
        )

        let storedToken = await userCore.currentToken()
        let loginRequired = await userCore.loginRequired()
        XCTAssertFalse(didCommit)
        XCTAssertNil(storedToken)
        XCTAssertTrue(loginRequired)
    }

    func testSDKRefreshSessionUsesRefreshPathAndNoRecursiveRefresh() {
        let endpoint = MavioAuthAPI.refreshSession()

        guard case .mavio(let path, let auth) = endpoint.destination else {
            XCTFail("Token refresh must use a Mavio destination")
            return
        }

        XCTAssertEqual(path, MavioCorePath.refreshToken.mavioPath)
        XCTAssertEqual(path.value, "/sessions/current/refresh")
        XCTAssertEqual(auth, .noRefresh)
        XCTAssertEqual(endpoint.method, .post)
        XCTAssertEqual(endpoint.cachePolicy, .noStore)
    }

    func testRefreshTokenIfNeededReturnsCurrentValidTokenWithoutRefresh() async throws {
        await UserCore.shared.update(token: Token(
            token: "stable-token",
            expiresAt: Date().addingTimeInterval(3600)
        ))

        do {
            let token = try await MavioAPIClient.refreshTokenIfNeeded()
            await UserCore.shared.clearSession()

            XCTAssertEqual(token, "stable-token")
        } catch {
            await UserCore.shared.clearSession()
            throw error
        }
    }

    func testAppAPIClientCommitAuthSessionRejectsStaleLoginAfterNewerLogin() async throws {
        let userCore = UserCore()
        let coordinator = makeFacadeTestCoordinator(userCore: userCore)
        let staleCommitGeneration = await MavioAPIClient.beginAuthSessionCommit(using: coordinator)
        let staleJWT = jwtDetail(token: "stale-login-token", expiresAtUnixSeconds: 4_102_444_800)

        await userCore.update(token: Token(
            token: "newer-login-token",
            expiresAt: Date(timeIntervalSince1970: 4_102_448_400)
        ))
        let didCommit = await MavioAPIClient.commitAuthSession(
            staleJWT,
            expectedSessionGeneration: staleCommitGeneration,
            using: coordinator
        )

        let storedToken = await userCore.currentToken()
        XCTAssertFalse(didCommit)
        XCTAssertEqual(storedToken?.token, "newer-login-token")
    }

    func testConcurrentLoginBeginsAuthorizeOnlyNewestEpochCommit() async throws {
        let userCore = UserCore()
        await userCore.clearSession()
        await userCore.update(token: Token(token: "account-a-token"))
        let coordinator = AppAuthSessionCoordinator(userCore: userCore) {
            jwtDetail(token: "unused-refresh-token", expiresAtUnixSeconds: 4_102_444_800)
        }

        async let firstGeneration = coordinator.beginAuthSessionCommit()
        async let secondGeneration = coordinator.beginAuthSessionCommit()
        let generations = try await [firstGeneration, secondGeneration].sorted()

        XCTAssertEqual(generations.count, 2)
        XCTAssertNotEqual(generations[0], generations[1])
        let staleDidCommit = await coordinator.commitAuthSession(
            jwtDetail(token: "stale-login-token", expiresAtUnixSeconds: 4_102_444_800),
            expectedSessionGeneration: generations[0]
        )
        let newestDidCommit = await coordinator.commitAuthSession(
            jwtDetail(token: "newest-login-token", expiresAtUnixSeconds: 4_102_444_800),
            expectedSessionGeneration: generations[1]
        )
        let currentLease = try coordinator.acquireNetworkRequestEpochLease()
        defer { currentLease.finish() }
        XCTAssertFalse(staleDidCommit)
        XCTAssertTrue(newestDidCommit)
        XCTAssertEqual(currentLease.epoch.rawValue, 2)
        let storedToken = await userCore.currentToken()?.token
        XCTAssertEqual(storedToken, "newest-login-token")
        await userCore.clearSession()
    }

    func testCancelledQueuedAuthSessionTransitionDoesNotRetireNextEpoch() async throws {
        let userCore = UserCore.shared
        await userCore.clearSession()
        await userCore.update(token: Token(token: "account-a-token"))
        let firstTransitionReachedUserCore = AsyncGate()
        let releaseFirstTransition = AsyncGate()
        let queuedTransitionRegistered = AsyncGate()
        let transitionCount = ProtectedCounter()
        let coordinator = AppAuthSessionCoordinator(
            userCore: userCore,
            beforeUserCoreUpdateForTesting: {
                await transitionCount.increment()
                if await transitionCount.value == 1 {
                    await firstTransitionReachedUserCore.open()
                    await releaseFirstTransition.wait()
                }
            },
            sessionTransitionWaiterRegisteredForTesting: {
                Task { await queuedTransitionRegistered.open() }
            }
        ) {
            jwtDetail(token: "unused-refresh-token", expiresAtUnixSeconds: 4_102_444_800)
        }
        let firstTransition = Task<UInt64, Error> {
            try await coordinator.beginAuthSessionCommit()
        }

        guard await XCTAssertGateOpens(
            firstTransitionReachedUserCore,
            "Timed out waiting for the first auth transition to hold the transition lock."
        ) else {
            await releaseFirstTransition.open()
            _ = await firstTransition.result
            await userCore.clearSession()
            return
        }
        let cancelledTransition = Task<UInt64, Error> {
            try await coordinator.beginAuthSessionCommit()
        }
        guard await XCTAssertGateOpens(
            queuedTransitionRegistered,
            "Timed out waiting for the second auth transition to queue."
        ) else {
            cancelledTransition.cancel()
            await releaseFirstTransition.open()
            _ = await firstTransition.result
            _ = await cancelledTransition.result
            await userCore.clearSession()
            return
        }

        cancelledTransition.cancel()
        await releaseFirstTransition.open()
        let firstGeneration = try await firstTransition.value
        await XCTAssertThrowsErrorAsync({
            _ = try await cancelledTransition.value
        }) { error in
            XCTAssertTrue(error is CancellationError, "Expected CancellationError, got \(error)")
        }

        let lease = try coordinator.acquireNetworkRequestEpochLease()
        defer { lease.finish() }
        let currentGeneration = await userCore.sessionGeneration()
        XCTAssertEqual(lease.epoch.rawValue, 1)
        XCTAssertEqual(currentGeneration, firstGeneration)
        await userCore.clearSession()
    }

    func testCancelledTransitionAfterWaiterHandoffReleasesTransitionPermit() async throws {
        let userCore = UserCore.shared
        await userCore.clearSession()
        await userCore.update(token: Token(token: "account-a-token"))
        let firstTransitionReachedUserCore = AsyncGate()
        let releaseFirstTransition = AsyncGate()
        let queuedTransitionRegistered = AsyncGate()
        let transitionCount = ProtectedCounter()
        let cancellation = CancellationActionBox()
        let coordinator = AppAuthSessionCoordinator(
            userCore: userCore,
            beforeUserCoreUpdateForTesting: {
                await transitionCount.increment()
                if await transitionCount.value == 1 {
                    await firstTransitionReachedUserCore.open()
                    await releaseFirstTransition.wait()
                }
            },
            sessionTransitionWaiterRegisteredForTesting: {
                Task { await queuedTransitionRegistered.open() }
            },
            sessionTransitionWaiterResumedForTesting: {
                cancellation.cancel()
            }
        ) {
            jwtDetail(token: "unused-refresh-token", expiresAtUnixSeconds: 4_102_444_800)
        }
        let firstTransition = Task<UInt64, Error> {
            try await coordinator.beginAuthSessionCommit()
        }

        guard await XCTAssertGateOpens(
            firstTransitionReachedUserCore,
            "Timed out waiting for the first auth transition."
        ) else {
            await releaseFirstTransition.open()
            _ = await firstTransition.result
            await userCore.clearSession()
            return
        }
        let cancelledTransition = Task<UInt64, Error> {
            try await coordinator.beginAuthSessionCommit()
        }
        cancellation.set { cancelledTransition.cancel() }
        guard await XCTAssertGateOpens(
            queuedTransitionRegistered,
            "Timed out waiting for the second auth transition to queue."
        ) else {
            cancelledTransition.cancel()
            await releaseFirstTransition.open()
            _ = await firstTransition.result
            _ = await cancelledTransition.result
            await userCore.clearSession()
            return
        }

        await releaseFirstTransition.open()
        let firstGeneration = try await firstTransition.value
        await XCTAssertThrowsErrorAsync({
            _ = try await cancelledTransition.value
        }) { error in
            XCTAssertTrue(error is CancellationError, "Expected CancellationError, got \(error)")
        }

        let transitionInProgress = try appAuthSessionTransitionInProgress(for: coordinator)
        XCTAssertFalse(transitionInProgress)
        guard !transitionInProgress else {
            coordinator.close()
            await userCore.clearSession()
            return
        }
        let nextGeneration = try await coordinator.beginAuthSessionCommit()
        XCTAssertEqual(nextGeneration, firstGeneration + 1)
        coordinator.close()
        await userCore.clearSession()
    }

    func testCloseBeforeSessionRetirementWriteBoundaryPreservesReplacementSession() async throws {
        let userCore = UserCore.shared
        await userCore.clearSession()
        await userCore.update(token: Token(token: "account-a-token"))
        let retirementReachedUserCore = AsyncGate()
        let releaseRetirement = AsyncGate()
        let coordinator = AppAuthSessionCoordinator(
            userCore: userCore,
            beforeUserCoreUpdateForTesting: {
                await retirementReachedUserCore.open()
                await releaseRetirement.wait()
            }
        ) {
            jwtDetail(token: "unused-refresh-token", expiresAtUnixSeconds: 4_102_444_800)
        }
        let beginLogin = Task<UInt64, Error> {
            try await coordinator.beginAuthSessionCommit()
        }

        guard await XCTAssertGateOpens(
            retirementReachedUserCore,
            "Timed out before the session retirement write boundary."
        ) else {
            await releaseRetirement.open()
            _ = await beginLogin.result
            await userCore.clearSession()
            return
        }
        coordinator.close()
        await userCore.update(token: Token(token: "replacement-token"))
        await releaseRetirement.open()

        await XCTAssertThrowsErrorAsync({
            _ = try await beginLogin.value
        }) { error in
            XCTAssertTrue(error is CancellationError, "Expected CancellationError, got \(error)")
        }
        let snapshot = await userCore.currentTokenSnapshot()
        XCTAssertEqual(snapshot.token?.token, "replacement-token")
        XCTAssertFalse(snapshot.loginRequired)
        await userCore.clearSession()
    }

    func testCancelledBeginAuthSessionCommitRevokesPendingAuthorizationAfterRetirement() async throws {
        let userCore = UserCore()
        await userCore.clearSession()
        await userCore.update(token: Token(token: "account-a-token"))
        await userCore.update(user: User(id: "account-a-user"))
        let generationBeforeRetirement = await userCore.sessionGeneration()
        let retirementFinished = AsyncGate()
        let releaseBegin = AsyncGate()
        let coordinator = AppAuthSessionCoordinator(
            userCore: userCore,
            afterSessionRetirementForTesting: {
                await retirementFinished.open()
                await Task.detached { await releaseBegin.wait() }.value
            }
        ) {
            jwtDetail(token: "unused-refresh-token", expiresAtUnixSeconds: 4_102_444_800)
        }
        let beginLogin = Task<UInt64, Error> {
            try await coordinator.beginAuthSessionCommit()
        }

        guard await XCTAssertGateOpens(
            retirementFinished,
            "Timed out waiting for login begin to retire the current session."
        ) else {
            beginLogin.cancel()
            await releaseBegin.open()
            _ = await beginLogin.result
            await userCore.clearSession()
            return
        }
        beginLogin.cancel()
        await releaseBegin.open()

        await XCTAssertThrowsErrorAsync({
            _ = try await beginLogin.value
        }) { error in
            XCTAssertTrue(error is CancellationError, "Expected CancellationError, got \(error)")
        }
        let retiredGeneration = await userCore.sessionGeneration()
        let retiredSnapshot = await userCore.currentTokenSnapshot()
        let retiredUser = await userCore.currentUser()
        let replacementLease = try coordinator.acquireNetworkRequestEpochLease()
        replacementLease.finish()

        XCTAssertEqual(retiredGeneration, generationBeforeRetirement + 1)
        XCTAssertNil(retiredSnapshot.token)
        XCTAssertNil(retiredUser)
        XCTAssertTrue(retiredSnapshot.loginRequired)
        XCTAssertEqual(replacementLease.epoch.rawValue, 1)

        let leakedGenerationDidCommit = await Task.detached {
            await coordinator.commitAuthSession(
                jwtDetail(token: "must-not-commit", expiresAtUnixSeconds: 4_102_444_800),
                expectedSessionGeneration: retiredGeneration
            )
        }.value
        let snapshotAfterRejectedCommit = await userCore.currentTokenSnapshot()
        XCTAssertFalse(leakedGenerationDidCommit)
        XCTAssertNil(snapshotAfterRejectedCommit.token)
        XCTAssertTrue(snapshotAfterRejectedCommit.loginRequired)

        let freshGeneration = try await coordinator.beginAuthSessionCommit()
        let freshDidCommit = await coordinator.commitAuthSession(
            jwtDetail(token: "account-b-token", expiresAtUnixSeconds: 4_102_444_800),
            expectedSessionGeneration: freshGeneration
        )
        let freshSnapshot = await userCore.currentTokenSnapshot()
        XCTAssertTrue(freshDidCommit)
        XCTAssertEqual(freshSnapshot.token?.token, "account-b-token")
        XCTAssertFalse(freshSnapshot.loginRequired)
        await userCore.clearSession()
    }

    func testPrecancelledAuthSessionCommitRejectsStoreAdmission() async throws {
        let userCore = UserCore.shared
        await userCore.clearSession()
        let coordinator = AppAuthSessionCoordinator(userCore: userCore) {
            jwtDetail(token: "unused-refresh-token", expiresAtUnixSeconds: 4_102_444_800)
        }
        let generation = try await coordinator.beginAuthSessionCommit()

        let commit = Task {
            withUnsafeCurrentTask { task in
                task?.cancel()
            }
            return await coordinator.commitAuthSession(
                jwtDetail(token: "must-not-commit", expiresAtUnixSeconds: 4_102_444_800),
                expectedSessionGeneration: generation
            )
        }

        let didCommit = await commit.value
        let snapshot = await userCore.currentTokenSnapshot()
        let retryDidCommit = await coordinator.commitAuthSession(
            jwtDetail(token: "must-not-commit-on-retry", expiresAtUnixSeconds: 4_102_444_800),
            expectedSessionGeneration: generation
        )
        let retrySnapshot = await userCore.currentTokenSnapshot()

        XCTAssertFalse(didCommit)
        XCTAssertNil(snapshot.token)
        XCTAssertEqual(snapshot.sessionGeneration, generation)
        XCTAssertTrue(snapshot.loginRequired)
        XCTAssertFalse(retryDidCommit)
        XCTAssertNil(retrySnapshot.token)
        XCTAssertEqual(retrySnapshot.sessionGeneration, generation)
        XCTAssertTrue(retrySnapshot.loginRequired)
        await userCore.clearSession()
    }

    func testAuthSessionCommitCancellationBeforeStoreAdmissionRevokesPendingCommit() async throws {
        let userCore = UserCore.shared
        await userCore.clearSession()
        let commitReachedStoreAdmission = AsyncGate()
        let releaseCommit = AsyncGate()
        let coordinator = AppAuthSessionCoordinator(
            userCore: userCore,
            beforeAuthSessionCommitUserCoreUpdateForTesting: {
                await commitReachedStoreAdmission.open()
                await Task.detached { await releaseCommit.wait() }.value
            }
        ) {
            jwtDetail(token: "unused-refresh-token", expiresAtUnixSeconds: 4_102_444_800)
        }
        let generation = try await coordinator.beginAuthSessionCommit()
        let commit = Task {
            await coordinator.commitAuthSession(
                jwtDetail(token: "must-not-commit", expiresAtUnixSeconds: 4_102_444_800),
                expectedSessionGeneration: generation
            )
        }

        guard await XCTAssertGateOpens(
            commitReachedStoreAdmission,
            "Timed out waiting for the login commit before store admission."
        ) else {
            commit.cancel()
            await releaseCommit.open()
            _ = await commit.value
            await userCore.clearSession()
            return
        }
        commit.cancel()
        await releaseCommit.open()

        let didCommit = await commit.value
        let snapshot = await userCore.currentTokenSnapshot()
        let retryDidCommit = await coordinator.commitAuthSession(
            jwtDetail(token: "must-not-commit-on-retry", expiresAtUnixSeconds: 4_102_444_800),
            expectedSessionGeneration: generation
        )
        let retrySnapshot = await userCore.currentTokenSnapshot()

        XCTAssertFalse(didCommit)
        XCTAssertNil(snapshot.token)
        XCTAssertEqual(snapshot.sessionGeneration, generation)
        XCTAssertTrue(snapshot.loginRequired)
        XCTAssertFalse(retryDidCommit)
        XCTAssertNil(retrySnapshot.token)
        XCTAssertEqual(retrySnapshot.sessionGeneration, generation)
        XCTAssertTrue(retrySnapshot.loginRequired)
        await userCore.clearSession()
    }

    func testAuthSessionCommitCancellationAfterStoreAdmissionCompletesExactlyOnce() async throws {
        let userCore = UserCore()
        await userCore.clearSession()
        let commitStoredToken = AsyncGate()
        let releaseCommit = AsyncGate()
        let coordinator = AppAuthSessionCoordinator(
            userCore: userCore,
            afterAuthSessionCommitUserCoreUpdateForTesting: {
                await commitStoredToken.open()
                await Task.detached { await releaseCommit.wait() }.value
            }
        ) {
            jwtDetail(token: "unused-refresh-token", expiresAtUnixSeconds: 4_102_444_800)
        }
        let generation = try await coordinator.beginAuthSessionCommit()
        let commit = Task {
            await coordinator.commitAuthSession(
                jwtDetail(token: "committed-login-token", expiresAtUnixSeconds: 4_102_444_800),
                expectedSessionGeneration: generation
            )
        }

        guard await XCTAssertGateOpens(
            commitStoredToken,
            "Timed out waiting for the login commit after store admission."
        ) else {
            commit.cancel()
            await releaseCommit.open()
            _ = await commit.value
            await userCore.clearSession()
            return
        }
        let admittedSnapshot = await userCore.currentTokenSnapshot()
        XCTAssertEqual(admittedSnapshot.token?.token, "committed-login-token")
        XCTAssertEqual(admittedSnapshot.sessionGeneration, generation + 1)
        XCTAssertFalse(admittedSnapshot.loginRequired)

        commit.cancel()
        await releaseCommit.open()
        let didCommit = await commit.value
        let retryDidCommit = await coordinator.commitAuthSession(
            jwtDetail(token: "must-not-commit-on-retry", expiresAtUnixSeconds: 4_102_444_800),
            expectedSessionGeneration: generation
        )
        let finalSnapshot = await userCore.currentTokenSnapshot()

        XCTAssertTrue(didCommit)
        XCTAssertFalse(retryDidCommit)
        XCTAssertEqual(finalSnapshot.token?.token, "committed-login-token")
        XCTAssertEqual(finalSnapshot.sessionGeneration, generation + 1)
        XCTAssertFalse(finalSnapshot.loginRequired)
        await userCore.clearSession()
    }

    func testCloseBeforeAuthSessionCommitWriteBoundaryRevokesPendingCommit() async throws {
        let userCore = UserCore.shared
        await userCore.clearSession()
        let commitReachedWriteBoundary = AsyncGate()
        let releaseCommit = AsyncGate()
        let coordinator = AppAuthSessionCoordinator(
            userCore: userCore,
            beforeAuthSessionCommitUserCoreUpdateForTesting: {
                await commitReachedWriteBoundary.open()
                await releaseCommit.wait()
            }
        ) {
            jwtDetail(token: "unused-refresh-token", expiresAtUnixSeconds: 4_102_444_800)
        }
        let generation = try await coordinator.beginAuthSessionCommit()
        let commit = Task {
            await coordinator.commitAuthSession(
                jwtDetail(token: "must-not-commit", expiresAtUnixSeconds: 4_102_444_800),
                expectedSessionGeneration: generation
            )
        }

        guard await XCTAssertGateOpens(
            commitReachedWriteBoundary,
            "Timed out waiting for the pending login commit before its UserCore write."
        ) else {
            await releaseCommit.open()
            _ = await commit.value
            await userCore.clearSession()
            return
        }
        coordinator.close()
        await releaseCommit.open()

        let didCommit = await commit.value
        let snapshot = await userCore.currentTokenSnapshot()
        XCTAssertFalse(didCommit)
        XCTAssertNil(snapshot.token)
        XCTAssertTrue(snapshot.loginRequired)
        await userCore.clearSession()
    }

    func testCloseAfterAuthSessionCommitWriteBoundaryPreservesSuccessfulResult() async throws {
        let userCore = UserCore()
        await userCore.clearSession()
        let commitStoredToken = AsyncGate()
        let releaseCommit = AsyncGate()
        let closeCleanupFinished = AsyncGate()
        let coordinator = AppAuthSessionCoordinator(
            userCore: userCore,
            closeOwnedResources: {
                Task {
                    await closeCleanupFinished.open()
                }
            },
            afterAuthSessionCommitUserCoreUpdateForTesting: {
                await commitStoredToken.open()
                await releaseCommit.wait()
            }
        ) {
            jwtDetail(token: "unused-refresh-token", expiresAtUnixSeconds: 4_102_444_800)
        }
        let generation = try await coordinator.beginAuthSessionCommit()
        let commit = Task {
            await coordinator.commitAuthSession(
                jwtDetail(token: "committed-login-token", expiresAtUnixSeconds: 4_102_444_800),
                expectedSessionGeneration: generation
            )
        }

        guard await XCTAssertGateOpens(
            commitStoredToken,
            "Timed out waiting for the login commit to suspend after storing its token."
        ) else {
            await releaseCommit.open()
            coordinator.close()
            _ = await commit.value
            await userCore.clearSession()
            return
        }
        coordinator.close()
        guard await XCTAssertGateOpens(
            closeCleanupFinished,
            "Timed out waiting for coordinator close cleanup."
        ) else {
            await releaseCommit.open()
            _ = await commit.value
            await userCore.clearSession()
            return
        }

        let suspendedSnapshot = await userCore.currentTokenSnapshot()
        XCTAssertEqual(suspendedSnapshot.token?.token, "committed-login-token")
        XCTAssertEqual(suspendedSnapshot.sessionGeneration, generation + 1)
        XCTAssertFalse(suspendedSnapshot.loginRequired)

        await releaseCommit.open()
        let didCommit = await commit.value
        let finalSnapshot = await userCore.currentTokenSnapshot()
        XCTAssertTrue(didCommit)
        XCTAssertEqual(finalSnapshot.token?.token, "committed-login-token")
        XCTAssertEqual(finalSnapshot.sessionGeneration, generation + 1)
        XCTAssertFalse(finalSnapshot.loginRequired)
        await userCore.clearSession()
    }

    func testSuspendedAuthSessionCommitDoesNotConsumeNewerPendingCommit() async throws {
        let userCore = UserCore()
        await userCore.clearSession()
        let oldCommitStoredToken = AsyncGate()
        let releaseOldCommit = AsyncGate()
        let coordinator = AppAuthSessionCoordinator(
            userCore: userCore,
            afterAuthSessionCommitUserCoreUpdateForTesting: {
                await oldCommitStoredToken.open()
                await releaseOldCommit.wait()
            }
        ) {
            jwtDetail(token: "unused-refresh-token", expiresAtUnixSeconds: 4_102_444_800)
        }
        let oldGeneration = try await coordinator.beginAuthSessionCommit()
        let oldCommit = Task {
            await coordinator.commitAuthSession(
                jwtDetail(token: "old-login-token", expiresAtUnixSeconds: 4_102_444_800),
                expectedSessionGeneration: oldGeneration
            )
        }

        guard await XCTAssertGateOpens(
            oldCommitStoredToken,
            "Timed out waiting for the old login commit to suspend after storing its token."
        ) else {
            await releaseOldCommit.open()
            _ = await oldCommit.value
            await userCore.clearSession()
            return
        }

        let newestGeneration = try await coordinator.beginAuthSessionCommit()
        await releaseOldCommit.open()
        let oldDidCommit = await oldCommit.value
        let newestDidCommit = await coordinator.commitAuthSession(
            jwtDetail(token: "newest-login-token", expiresAtUnixSeconds: 4_102_444_800),
            expectedSessionGeneration: newestGeneration
        )

        XCTAssertFalse(oldDidCommit)
        XCTAssertTrue(newestDidCommit)
        let storedToken = await userCore.currentToken()?.token
        XCTAssertEqual(storedToken, "newest-login-token")
        await userCore.clearSession()
    }

    func testAppAPIClientSignOutClearsLocalSessionAfterServerSignOut() async throws {
        await UserCore.shared.clearSession()
        await UserCore.shared.update(token: Token(
            token: "local-session-token",
            expiresAt: Date(timeIntervalSince1970: 4_102_444_800)
        ))
        SignOutURLProtocol.state.reset(statusCode: HTTPStatusCode.noContent.rawValue)
        let client = try makeSignOutTestClient()
        let sessionOwner = try XCTUnwrap(client.sessionOwner)
        defer {
            sessionOwner.invalidateAndCancel()
            SignOutURLProtocol.state.reset(statusCode: HTTPStatusCode.noContent.rawValue)
        }

        try await MavioAPIClient.signOut(using: client)

        let storedToken = await UserCore.shared.currentToken()
        let loginRequired = await UserCore.shared.loginRequired()
        XCTAssertNil(storedToken)
        XCTAssertTrue(loginRequired)
        XCTAssertEqual(SignOutURLProtocol.state.loadedPaths, ["/sessions/current"])
        XCTAssertEqual(SignOutURLProtocol.state.authorizationHeaders, ["Bearer local-session-token"])
        await UserCore.shared.clearSession()
    }

    func testAppAPIClientSignOutRetiresLocalSessionBeforeDelayedServerResponse() async throws {
        let responseStarted = AsyncGate()
        let releaseResponse = AsyncGate()
        await UserCore.shared.clearSession()
        await UserCore.shared.update(token: Token(
            token: "local-session-token",
            expiresAt: Date(timeIntervalSince1970: 4_102_444_800)
        ))
        SignOutURLProtocol.state.reset(statusCode: HTTPStatusCode.noContent.rawValue) {
            await responseStarted.open()
            await releaseResponse.wait()
        }
        let client = try makeSignOutTestClient()
        let sessionOwner = try XCTUnwrap(client.sessionOwner)
        defer {
            sessionOwner.invalidateAndCancel()
            SignOutURLProtocol.state.reset(statusCode: HTTPStatusCode.noContent.rawValue)
        }

        let signOut = Task {
            try await MavioAPIClient.signOut(using: client)
        }
        await responseStarted.wait()

        let storedToken = await UserCore.shared.currentToken()
        let loginRequired = await UserCore.shared.loginRequired()
        XCTAssertNil(storedToken)
        XCTAssertTrue(loginRequired)

        await releaseResponse.open()
        try await signOut.value
        await UserCore.shared.clearSession()
    }

    func testAppAPIClientSignOutSendsRetiredATokenAndPreservesNewerBLogin() async throws {
        let responseStarted = AsyncGate()
        let releaseResponse = AsyncGate()
        let userCore = UserCore()
        await userCore.update(token: Token(
            token: "a-token",
            expiresAt: Date(timeIntervalSince1970: 4_102_444_800)
        ))
        SignOutURLProtocol.state.reset(statusCode: HTTPStatusCode.noContent.rawValue) {
            await responseStarted.open()
            await releaseResponse.wait()
        }
        let (client, coordinator) = try makeSignOutTestClientAndCoordinator(userCore: userCore)
        let sessionOwner = try XCTUnwrap(client.sessionOwner)
        defer {
            sessionOwner.invalidateAndCancel()
            SignOutURLProtocol.state.reset(statusCode: HTTPStatusCode.noContent.rawValue)
        }

        let signOut = Task {
            try await MavioAPIClient.signOut(using: client, coordinator: coordinator)
        }
        await responseStarted.wait()

        XCTAssertEqual(SignOutURLProtocol.state.authorizationHeaders, ["Bearer a-token"])
        let bGeneration = try await coordinator.beginAuthSessionCommit()
        let didCommitB = await coordinator.commitAuthSession(
            jwtDetail(token: "b-token", expiresAtUnixSeconds: 4_102_444_800),
            expectedSessionGeneration: bGeneration
        )
        XCTAssertTrue(didCommitB)

        await releaseResponse.open()
        try await signOut.value

        let storedBToken = await userCore.currentToken()?.token
        let loginRequiredAfterBLogin = await userCore.loginRequired()
        XCTAssertEqual(storedBToken, "b-token")
        XCTAssertFalse(loginRequiredAfterBLogin)
    }

    func testSplitSignOutUsesOneCapturedTokenExactlyOnceAfterLocalRetirement() async throws {
        let userCore = UserCore()
        await userCore.update(token: Token(
            token: "captured-account-a-token",
            expiresAt: Date(timeIntervalSince1970: 4_102_444_800)
        ))
        SignOutURLProtocol.state.reset(statusCode: HTTPStatusCode.noContent.rawValue)
        let (client, coordinator) = try makeSignOutTestClientAndCoordinator(userCore: userCore)
        let sessionOwner = try XCTUnwrap(client.sessionOwner)
        defer {
            sessionOwner.invalidateAndCancel()
            SignOutURLProtocol.state.reset(statusCode: HTTPStatusCode.noContent.rawValue)
        }

        let capturedRetirement = try await MavioAPIClient.retireSessionForSignOut(
            using: coordinator
        )
        let retirement = try XCTUnwrap(capturedRetirement)

        let retiredToken = await userCore.currentToken()
        let retiredLoginRequired = await userCore.loginRequired()
        let retiredLifecycleGeneration = await userCore.accountLifecycleGeneration()
        XCTAssertNil(retiredToken)
        XCTAssertTrue(retiredLoginRequired)
        XCTAssertEqual(
            retirement.accountLifecycleGeneration,
            retiredLifecycleGeneration
        )
        await userCore.update(token: Token(
            token: "new-account-b-token",
            expiresAt: Date(timeIntervalSince1970: 4_102_448_400)
        ))

        try await MavioAPIClient.sendRetiredSessionSignOut(retirement.authorization, using: client)
        try await MavioAPIClient.sendRetiredSessionSignOut(retirement.authorization, using: client)

        XCTAssertEqual(SignOutURLProtocol.state.loadedPaths, ["/sessions/current"])
        XCTAssertEqual(
            SignOutURLProtocol.state.authorizationHeaders,
            ["Bearer captured-account-a-token"]
        )
        let currentToken = await userCore.currentToken()?.token
        XCTAssertEqual(currentToken, "new-account-b-token")
    }

    func testSendUncommittedSessionRevokeUsesCapturedTokenWithoutRefresh() async throws {
        SignOutURLProtocol.state.reset(statusCode: HTTPStatusCode.noContent.rawValue)
        let client = try makeSignOutTestClient(userCore: UserCore())
        let sessionOwner = try XCTUnwrap(client.sessionOwner)
        defer {
            sessionOwner.invalidateAndCancel()
            SignOutURLProtocol.state.reset(statusCode: HTTPStatusCode.noContent.rawValue)
        }

        try await MavioAPIClient.sendUncommittedSessionRevoke(
            jwt: jwtDetail(token: "uncommitted-token", expiresAtUnixSeconds: 4_102_444_800),
            using: client
        )

        XCTAssertEqual(SignOutURLProtocol.state.loadedPaths, ["/sessions/current"])
        XCTAssertEqual(SignOutURLProtocol.state.authorizationHeaders, ["Bearer uncommitted-token"])
    }

    func testSignOutRetirementPreventsSameSessionRefreshFromRestoringAToken() async throws {
        let refreshStarted = AsyncGate()
        let releaseRefresh = AsyncGate()
        await UserCore.shared.clearSession()
        await UserCore.shared.update(token: Token(token: "a-token", expiresAt: Date(timeIntervalSince1970: 0)))
        let coordinator = AppAuthSessionCoordinator(userCore: UserCore.shared) {
            await refreshStarted.open()
            await releaseRefresh.wait()
            return jwtDetail(token: "refreshed-a-token", expiresAtUnixSeconds: 4_102_444_800)
        }
        let refresh = Task {
            try await coordinator.accessToken(policy: .forceRefresh)
        }
        await refreshStarted.wait()

        _ = try await coordinator.retireSessionForSignOut()
        let tokenAfterRetirement = await UserCore.shared.currentToken()
        let loginRequiredAfterRetirement = await UserCore.shared.loginRequired()
        XCTAssertNil(tokenAfterRetirement)
        XCTAssertTrue(loginRequiredAfterRetirement)

        await releaseRefresh.open()
        _ = try? await refresh.value
        let tokenAfterRefresh = await UserCore.shared.currentToken()
        let loginRequiredAfterRefresh = await UserCore.shared.loginRequired()
        XCTAssertNil(tokenAfterRefresh)
        XCTAssertTrue(loginRequiredAfterRefresh)
        await UserCore.shared.clearSession()
    }

    func testAppAPIClientSignOutWithoutTokenSkipsServerRequest() async throws {
        await UserCore.shared.clearSession()
        SignOutURLProtocol.state.reset(statusCode: HTTPStatusCode.noContent.rawValue)
        let client = try makeSignOutTestClient()
        let sessionOwner = try XCTUnwrap(client.sessionOwner)
        defer {
            sessionOwner.invalidateAndCancel()
            SignOutURLProtocol.state.reset(statusCode: HTTPStatusCode.noContent.rawValue)
        }

        try await MavioAPIClient.signOut(using: client)

        XCTAssertTrue(SignOutURLProtocol.state.loadedPaths.isEmpty)
        let loginRequired = await UserCore.shared.loginRequired()
        XCTAssertTrue(loginRequired)
        await UserCore.shared.clearSession()
    }

    func testAppAPIClientSignOutServerFailureDoesNotRestoreLocalSessionOrRetry() async throws {
        await UserCore.shared.clearSession()
        await UserCore.shared.update(token: Token(
            token: "a-token",
            expiresAt: Date(timeIntervalSince1970: 4_102_444_800)
        ))
        SignOutURLProtocol.state.reset(statusCode: HTTPStatusCode.serviceUnavailable.rawValue)
        let client = try makeSignOutTestClient()
        let sessionOwner = try XCTUnwrap(client.sessionOwner)
        defer {
            sessionOwner.invalidateAndCancel()
            SignOutURLProtocol.state.reset(statusCode: HTTPStatusCode.noContent.rawValue)
        }

        do {
            try await MavioAPIClient.signOut(using: client)
            XCTFail("Expected sign-out server failure")
        } catch {
            XCTAssertTrue(error is NetworkError)
        }

        XCTAssertEqual(SignOutURLProtocol.state.loadedPaths, ["/sessions/current"])
        let storedToken = await UserCore.shared.currentToken()
        let loginRequired = await UserCore.shared.loginRequired()
        XCTAssertNil(storedToken)
        XCTAssertTrue(loginRequired)
        await UserCore.shared.clearSession()
    }

    func testAppAPIClientSignOutTransportFailureDoesNotRestoreLocalSession() async throws {
        await UserCore.shared.clearSession()
        await UserCore.shared.update(token: Token(
            token: "a-token",
            expiresAt: Date(timeIntervalSince1970: 4_102_444_800)
        ))
        SignOutURLProtocol.state.reset(
            statusCode: HTTPStatusCode.noContent.rawValue,
            transportErrorCode: .notConnectedToInternet
        )
        let client = try makeSignOutTestClient()
        let sessionOwner = try XCTUnwrap(client.sessionOwner)
        defer {
            sessionOwner.invalidateAndCancel()
            SignOutURLProtocol.state.reset(statusCode: HTTPStatusCode.noContent.rawValue)
        }

        do {
            try await MavioAPIClient.signOut(using: client)
            XCTFail("Expected sign-out transport failure")
        } catch {
            XCTAssertFalse(error is CancellationError)
        }

        XCTAssertEqual(SignOutURLProtocol.state.loadedPaths, ["/sessions/current"])
        let storedToken = await UserCore.shared.currentToken()
        let loginRequired = await UserCore.shared.loginRequired()
        XCTAssertNil(storedToken)
        XCTAssertTrue(loginRequired)
        await UserCore.shared.clearSession()
    }

    func testAppAPIClientSignOutDoesNotClearNewerLogin() async throws {
        await UserCore.shared.clearSession()
        await UserCore.shared.update(token: Token(
            token: "local-session-token",
            expiresAt: Date(timeIntervalSince1970: 4_102_444_800)
        ))
        SignOutURLProtocol.state.reset(statusCode: HTTPStatusCode.noContent.rawValue) {
            await UserCore.shared.update(token: Token(
                token: "newer-login-token",
                expiresAt: Date(timeIntervalSince1970: 4_102_448_400)
            ))
        }
        let client = try makeSignOutTestClient()
        let sessionOwner = try XCTUnwrap(client.sessionOwner)
        defer {
            sessionOwner.invalidateAndCancel()
            SignOutURLProtocol.state.reset(statusCode: HTTPStatusCode.noContent.rawValue)
        }

        try await MavioAPIClient.signOut(using: client)

        let storedToken = await UserCore.shared.currentToken()?.token
        let loginRequired = await UserCore.shared.loginRequired()
        XCTAssertEqual(storedToken, "newer-login-token")
        XCTAssertFalse(loginRequired)
        await UserCore.shared.clearSession()
    }

    func testAppAPIClientSignOutDoesNotRefreshExpiredTokenBeforeClearingLocalSession() async throws {
        await UserCore.shared.clearSession()
        await UserCore.shared.update(token: Token(
            token: "expired-sign-out-token",
            expiresAt: Date(timeIntervalSince1970: 0)
        ))
        SignOutURLProtocol.state.reset(statusCode: HTTPStatusCode.noContent.rawValue)
        let client = try makeSignOutTestClient()
        let sessionOwner = try XCTUnwrap(client.sessionOwner)
        defer {
            sessionOwner.invalidateAndCancel()
            SignOutURLProtocol.state.reset(statusCode: HTTPStatusCode.noContent.rawValue)
        }

        try await MavioAPIClient.signOut(using: client)

        let storedToken = await UserCore.shared.currentToken()
        let loginRequired = await UserCore.shared.loginRequired()
        XCTAssertNil(storedToken)
        XCTAssertTrue(loginRequired)
        XCTAssertEqual(SignOutURLProtocol.state.loadedPaths, ["/sessions/current"])
        XCTAssertEqual(SignOutURLProtocol.state.authorizationHeaders, ["Bearer expired-sign-out-token"])
        await UserCore.shared.clearSession()
    }

    func testAppAPIClientSignOutMatchesSharedAppAuthSessionFixtures() async throws {
        for testCase in try appAuthSessionFixtureCases() {
            XCTAssertEqual(testCase.operation, "signOut", testCase.name)
            await UserCore.shared.clearSession()
            await UserCore.shared.update(token: Token(
                token: testCase.initialToken,
                expiresAt: Date(timeIntervalSince1970: TimeInterval(testCase.initialExpiresAtUnixSeconds))
            ))
            SignOutURLProtocol.state.reset(statusCode: testCase.responseStatus) {
                if let replacementToken = testCase.replacementTokenBeforeResponse,
                   let replacementExpiry = testCase.replacementExpiresAtUnixSeconds {
                    await UserCore.shared.update(token: Token(
                        token: replacementToken,
                        expiresAt: Date(timeIntervalSince1970: TimeInterval(replacementExpiry))
                    ))
                }
            }
            let client = try makeSignOutTestClient()
            let sessionOwner = try XCTUnwrap(client.sessionOwner)

            try await MavioAPIClient.signOut(using: client)

            let storedToken = await UserCore.shared.currentToken()?.token
            let loginRequired = await UserCore.shared.loginRequired()
            XCTAssertEqual(storedToken, testCase.expectedStoredToken, testCase.name)
            XCTAssertEqual(loginRequired, testCase.expectedLoginRequired, testCase.name)
            XCTAssertEqual(SignOutURLProtocol.state.loadedPaths, testCase.expectedLoadedPaths, testCase.name)
            XCTAssertEqual(
                SignOutURLProtocol.state.authorizationHeaders,
                testCase.expectedAuthorizationHeaders.map(Optional.some),
                testCase.name
            )
            await UserCore.shared.clearSession()
            sessionOwner.invalidateAndCancel()
            SignOutURLProtocol.state.reset(statusCode: HTTPStatusCode.noContent.rawValue)
        }
    }

    func testAppTokenDescriptionDoesNotExposeRawToken() {
        let token = Token(token: "app-token-secret", expiresAt: Date(timeIntervalSince1970: 4_102_444_800))
        let description = String(describing: token)

        XCTAssertFalse(description.contains("app-token-secret"), description)
        XCTAssertTrue(description.contains("tokenPresent=true"), description)
    }

    func testAppAuthSessionCoordinatorRefreshesTokenWithUnknownExpiry() async throws {
        let userCore = UserCore.shared
        await userCore.update(token: Token(
            token: "unknown-expiry-token",
            expiresAt: nil
        ))
        let refreshedToken = jwtDetail(
            token: "refreshed-token",
            expiresAtUnixSeconds: 4_102_444_800
        )
        let expectedToken = Token(token: "refreshed-token", expiresAt: refreshedToken.expiresAtDate)
        let coordinator = AppAuthSessionCoordinator(userCore: userCore) {
            refreshedToken
        }

        do {
            let result = try await coordinator.accessToken(policy: .reuseIfValid)

            XCTAssertEqual(result.accessToken, "refreshed-token")
            let storedToken = await userCore.currentToken()
            XCTAssertEqual(storedToken, expectedToken)
            await userCore.clearSession()
        } catch {
            await userCore.clearSession()
            throw error
        }
    }

    func testAppAuthSessionCoordinatorConcurrentAppRefreshCallersShareOneLoadedSession() async throws {
        let userCore = UserCore.shared
        await userCore.update(token: Token(
            token: "expired-app-token",
            expiresAt: Date().addingTimeInterval(-3600)
        ))
        let callersReady = expectation(description: "all app refresh callers are ready")
        callersReady.expectedFulfillmentCount = 3
        let callersStartGate = AsyncGate()
        let loaderGate = AsyncGate()
        let loaderCallCounter = ProtectedCounter()
        let loadedJWT = jwtDetail(token: "fresh-app-token", expiresAtUnixSeconds: 4_102_444_800)
        let coordinator = AppAuthSessionCoordinator(userCore: userCore, refreshTokenLoader: {
            await loaderCallCounter.increment()
            await loaderGate.wait()
            return loadedJWT
        })
        var tasks: [Task<AuthSessionAccessToken, Error>] = []

        do {
            let refreshFlightObserver = try appAuthSessionRefreshFlightObserver(for: coordinator)
            let policies: [AuthTokenRefreshPolicy] = [.forceRefresh, .forceRefresh, .forceRefresh]
            tasks = policies.map { policy in
                Task {
                    callersReady.fulfill()
                    await callersStartGate.wait()
                    return try await coordinator.accessToken(policy: policy)
                }
            }

            await fulfillment(of: [callersReady], timeout: 1.0)
            await callersStartGate.open()
            try await waitForAppAuthRefreshWaiterCount(refreshFlightObserver, expectedCount: 3)
            await loaderGate.open()

            var results: [AuthSessionAccessToken] = []
            for task in tasks {
                results.append(try await task.value)
            }

            XCTAssertEqual(results.map(\.accessToken), [
                "fresh-app-token",
                "fresh-app-token",
                "fresh-app-token"
            ])
            let loaderCallCount = await loaderCallCounter.value
            XCTAssertEqual(loaderCallCount, 1)
            let storedToken = await userCore.currentToken()?.token
            XCTAssertEqual(storedToken, "fresh-app-token")
            await userCore.clearSession()
        } catch {
            await callersStartGate.open()
            await loaderGate.open()
            await cancelAndDrain(tasks)
            await userCore.clearSession()
            throw error
        }
    }

    func testAppAuthSessionCoordinatorAccessTokenCommitsLoadedTokenThroughRefreshPipeline() async throws {
        await UserCore.shared.clearSession()
        let loadedJWT = jwtDetail(token: "fresh-token", expiresAtUnixSeconds: 4_102_444_800)
        let expectedToken = Token(token: "fresh-token", expiresAt: loadedJWT.expiresAtDate)
        let coordinator = AppAuthSessionCoordinator {
            let tokenBeforeLoadReturns = await UserCore.shared.currentToken()
            XCTAssertNil(tokenBeforeLoadReturns)
            return loadedJWT
        }

        do {
            let result = try await coordinator.accessToken(policy: .forceRefresh)

            XCTAssertEqual(result.accessToken, "fresh-token")
            let storedToken = await UserCore.shared.currentToken()
            XCTAssertEqual(storedToken, expectedToken)
            await UserCore.shared.clearSession()
        } catch {
            await UserCore.shared.clearSession()
            throw error
        }
    }

    func testAppAuthSessionCoordinatorRejectsSecondPreStagedCommitAfterFirstCommitChangesSession() async throws {
        let userCore = UserCore.shared
        await userCore.clearSession()
        let first = jwtDetail(token: "first-token", expiresAtUnixSeconds: 4_102_444_800)
        let second = jwtDetail(token: "second-token", expiresAtUnixSeconds: 4_102_448_400)
        let loader = QueuedTokenRefreshLoader(tokens: [first, second])
        let coordinator = AppAuthSessionCoordinator(userCore: userCore, refreshTokenLoader: {
            try await loader.load()
        })

        do {
            let firstResult = try await coordinator.loadRefreshedSession()
            let secondResult = try await coordinator.loadRefreshedSession()

            try await coordinator.commitRefreshedSession(firstResult)
            let firstStoredToken = await userCore.currentToken()?.token
            XCTAssertEqual(firstStoredToken, "first-token")

            await XCTAssertThrowsErrorAsync({
                try await coordinator.commitRefreshedSession(secondResult)
            }) { error in
                XCTAssertEqual(error as? AppAuthSessionCoordinatorError, .staleRefreshCommit)
            }
            let secondStoredToken = await userCore.currentToken()?.token
            XCTAssertEqual(secondStoredToken, "first-token")
            await userCore.clearSession()
        } catch {
            await userCore.clearSession()
            throw error
        }
    }

    func testAppAuthSessionCoordinatorRejectsStaleRefreshCommitAfterExactEntryWasConsumed() async throws {
        let userCore = UserCore.shared
        await userCore.clearSession()
        let token = jwtDetail(token: "token", expiresAtUnixSeconds: 4_102_444_800)
        let loader = QueuedTokenRefreshLoader(tokens: [token])
        let coordinator = AppAuthSessionCoordinator(userCore: userCore, refreshTokenLoader: {
            try await loader.load()
        })

        do {
            let result = try await coordinator.loadRefreshedSession()

            try await coordinator.commitRefreshedSession(result)

            await XCTAssertThrowsErrorAsync({
                try await coordinator.commitRefreshedSession(result)
            }) { error in
                XCTAssertEqual(error as? AppAuthSessionCoordinatorError, .staleRefreshCommit)
            }
            await userCore.clearSession()
        } catch {
            await userCore.clearSession()
            throw error
        }
    }

    func testAppAuthSessionCoordinatorCloseClearsLoadedRefreshAndOwnedResourcesOnce() async throws {
        let userCore = UserCore.shared
        await userCore.clearSession()
        let closeCalls = ProtectedCounter()
        let coordinator = AppAuthSessionCoordinator(
            userCore: userCore,
            closeOwnedResources: {
                Task {
                    await closeCalls.increment()
                }
            },
            refreshTokenLoader: {
                jwtDetail(token: "closed-token", expiresAtUnixSeconds: 4_102_444_800)
            }
        )

        let result = try await coordinator.loadRefreshedSession()

        coordinator.close()
        coordinator.close()

        await XCTAssertThrowsErrorAsync({
            try await coordinator.commitRefreshedSession(result)
        }) { error in
            XCTAssertEqual(error as? AppAuthSessionCoordinatorError, .staleRefreshCommit)
        }
        await waitForProtectedCounter(closeCalls, expectedCount: 1)
    }

    func testAppAuthSessionCoordinatorCloseRejectsNewTokenReadsAndLoads() async throws {
        let userCore = UserCore.shared
        await userCore.clearSession()
        await userCore.update(token: Token(
            token: "valid-token",
            expiresAt: Date(timeIntervalSince1970: 4_102_444_800)
        ))
        let loadCalls = ProtectedCounter()
        let coordinator = AppAuthSessionCoordinator(userCore: userCore) {
            await loadCalls.increment()
            return jwtDetail(token: "unexpected-token", expiresAtUnixSeconds: 4_102_448_400)
        }

        coordinator.close()

        await XCTAssertThrowsErrorAsync({
            try await coordinator.accessToken(policy: .reuseIfValid)
        }) { error in
            XCTAssertTrue(error is CancellationError, "Expected CancellationError, got \(error)")
        }
        await XCTAssertThrowsErrorAsync({
            try await coordinator.currentAccessTokenContext()
        }) { error in
            XCTAssertTrue(error is CancellationError, "Expected CancellationError, got \(error)")
        }
        await XCTAssertThrowsErrorAsync({
            try await coordinator.loadRefreshedSession()
        }) { error in
            XCTAssertTrue(error is CancellationError, "Expected CancellationError, got \(error)")
        }
        let loadCallCount = await loadCalls.value
        XCTAssertEqual(loadCallCount, 0)
        let storedToken = await userCore.currentToken()?.token
        XCTAssertEqual(storedToken, "valid-token")
        await userCore.clearSession()
    }

    func testClosedCoordinatorSignOutPreservesCurrentSessionWithoutReopeningAdmissionOrRefreshScope() async throws {
        let userCore = UserCore.shared
        await userCore.clearSession()
        await userCore.update(token: Token(token: "account-a-token"))
        let coordinator = AppAuthSessionCoordinator(userCore: userCore) {
            jwtDetail(token: "unexpected-refresh-token", expiresAtUnixSeconds: 4_102_444_800)
        }
        let initialLease = try coordinator.acquireNetworkRequestEpochLease()
        let initialScope = try appAuthSessionRefreshFlightObserver(for: coordinator)

        coordinator.close()

        XCTAssertThrowsError(try initialLease.checkActive()) { error in
            XCTAssertTrue(error is CancellationError)
        }
        XCTAssertThrowsError(try coordinator.acquireNetworkRequestEpochLease()) { error in
            XCTAssertTrue(error is CancellationError)
        }

        _ = try await coordinator.retireSessionForSignOut()

        let scopeAfterSignOut = try appAuthSessionRefreshFlightObserver(for: coordinator)
        let currentToken = await userCore.currentToken()
        let loginRequired = await userCore.loginRequired()
        XCTAssertTrue(initialScope.session === scopeAfterSignOut.session)
        XCTAssertEqual(currentToken?.token, "account-a-token")
        XCTAssertFalse(loginRequired)
        XCTAssertThrowsError(try coordinator.acquireNetworkRequestEpochLease()) { error in
            XCTAssertTrue(error is CancellationError)
        }
        await userCore.clearSession()
    }

    func testCloseDuringSignOutRetirementCannotReopenAdmissionOrClearCurrentSession() async throws {
        let userCore = UserCore()
        await userCore.clearSession()
        await userCore.update(token: Token(token: "account-a-token"))
        let retirementStarted = AsyncGate()
        let releaseRetirement = AsyncGate()
        let coordinator = AppAuthSessionCoordinator(
            userCore: userCore,
            beforeUserCoreUpdateForTesting: {
                await retirementStarted.open()
                await releaseRetirement.wait()
            }
        ) {
            jwtDetail(token: "unexpected-refresh-token", expiresAtUnixSeconds: 4_102_444_800)
        }
        let initialLease = try coordinator.acquireNetworkRequestEpochLease()
        let initialScope = try appAuthSessionRefreshFlightObserver(for: coordinator)
        let signOut = Task {
            try await coordinator.retireSessionForSignOut()
        }

        guard await XCTAssertGateOpens(
            retirementStarted,
            "Sign-out should suspend immediately before retiring UserCore."
        ) else {
            await releaseRetirement.open()
            _ = try? await signOut.value
            await userCore.clearSession()
            return
        }

        coordinator.close()
        XCTAssertThrowsError(try initialLease.checkActive()) { error in
            XCTAssertTrue(error is CancellationError)
        }
        XCTAssertThrowsError(try coordinator.acquireNetworkRequestEpochLease()) { error in
            XCTAssertTrue(error is CancellationError)
        }

        await releaseRetirement.open()
        _ = try? await signOut.value

        let scopeAfterSignOut = try appAuthSessionRefreshFlightObserver(for: coordinator)
        let tokenAfterSignOut = await userCore.currentToken()
        let loginRequiredAfterSignOut = await userCore.loginRequired()
        XCTAssertTrue(initialScope.session === scopeAfterSignOut.session)
        XCTAssertEqual(tokenAfterSignOut?.token, "account-a-token")
        XCTAssertFalse(loginRequiredAfterSignOut)

        let replacementCoordinator = AppAuthSessionCoordinator(userCore: userCore) {
            jwtDetail(token: "unused-refresh-token", expiresAtUnixSeconds: 4_102_444_800)
        }
        let replacementGeneration = try await replacementCoordinator.beginAuthSessionCommit()
        let didCommitReplacement = await replacementCoordinator.commitAuthSession(
            jwtDetail(token: "account-b-token", expiresAtUnixSeconds: 4_102_444_800),
            expectedSessionGeneration: replacementGeneration
        )
        XCTAssertTrue(didCommitReplacement)
        await coordinator.handleRefreshFailure()

        let storedToken = await userCore.currentToken()?.token
        let loginRequired = await userCore.loginRequired()
        XCTAssertEqual(storedToken, "account-b-token")
        XCTAssertFalse(loginRequired)
        XCTAssertThrowsError(try coordinator.acquireNetworkRequestEpochLease()) { error in
            XCTAssertTrue(error is CancellationError)
        }
        replacementCoordinator.close()
        await userCore.clearSession()
    }

    func testCloseAfterLocalSignOutRetirementCannotInstallReplacementRefreshScope() async throws {
        let userCore = UserCore.shared
        await userCore.clearSession()
        await userCore.update(token: Token(token: "account-a-token"))
        let retirementFinished = AsyncGate()
        let releaseScopeReplacement = AsyncGate()
        let coordinator = AppAuthSessionCoordinator(
            userCore: userCore,
            afterSessionRetirementForTesting: {
                await retirementFinished.open()
                await releaseScopeReplacement.wait()
            }
        ) {
            jwtDetail(token: "unexpected-refresh-token", expiresAtUnixSeconds: 4_102_444_800)
        }
        let initialLease = try coordinator.acquireNetworkRequestEpochLease()
        let initialScope = try appAuthSessionRefreshFlightObserver(for: coordinator)
        let signOut = Task {
            try await coordinator.retireSessionForSignOut()
        }

        guard await XCTAssertGateOpens(
            retirementFinished,
            "Sign-out should suspend after local retirement and before replacing its refresh scope."
        ) else {
            await releaseScopeReplacement.open()
            _ = try? await signOut.value
            await userCore.clearSession()
            return
        }
        let tokenAfterRetirement = await userCore.currentToken()
        let loginRequiredAfterRetirement = await userCore.loginRequired()
        XCTAssertNil(tokenAfterRetirement)
        XCTAssertTrue(loginRequiredAfterRetirement)

        coordinator.close()
        XCTAssertThrowsError(try initialLease.checkActive()) { error in
            XCTAssertTrue(error is CancellationError)
        }
        XCTAssertThrowsError(try coordinator.acquireNetworkRequestEpochLease()) { error in
            XCTAssertTrue(error is CancellationError)
        }

        await releaseScopeReplacement.open()
        _ = try? await signOut.value

        let scopeAfterSignOut = try appAuthSessionRefreshFlightObserver(for: coordinator)
        XCTAssertTrue(initialScope.session === scopeAfterSignOut.session)
        XCTAssertThrowsError(try coordinator.acquireNetworkRequestEpochLease()) { error in
            XCTAssertTrue(error is CancellationError)
        }
        await userCore.clearSession()
    }

    func testAppAuthSessionCoordinatorCurrentTokenContextCloseRaceDoesNotReturnToken() async throws {
        let userCore = UserCore.shared
        await userCore.clearSession()
        await userCore.update(token: Token(
            token: "valid-token",
            expiresAt: Date(timeIntervalSince1970: 4_102_444_800)
        ))
        let snapshotStarted = AsyncGate()
        let releaseSnapshot = AsyncGate()
        let coordinator = AppAuthSessionCoordinator(
            userCore: userCore,
            beforeCurrentTokenContextSnapshotForTesting: {
                await snapshotStarted.open()
                await releaseSnapshot.wait()
            }
        ) {
            jwtDetail(token: "unexpected-token", expiresAtUnixSeconds: 4_102_448_400)
        }
        let tokenRequest = Task {
            try await coordinator.currentAccessTokenContext()
        }

        do {
            guard await XCTAssertGateOpens(
                snapshotStarted,
                "Current-token context should suspend before returning snapshot token"
            ) else {
                await releaseSnapshot.open()
                tokenRequest.cancel()
                _ = await tokenRequest.result
                await userCore.clearSession()
                return
            }

            coordinator.close()
            await releaseSnapshot.open()
            await XCTAssertThrowsErrorAsync({
                _ = try await tokenRequest.value
            }) { error in
                XCTAssertTrue(error is CancellationError, "Expected CancellationError, got \(error)")
            }
            let storedToken = await userCore.currentToken()?.token
            XCTAssertEqual(storedToken, "valid-token")
            await userCore.clearSession()
        } catch {
            await releaseSnapshot.open()
            tokenRequest.cancel()
            _ = await tokenRequest.result
            await userCore.clearSession()
            throw error
        }
    }

    func testAppAuthSessionCoordinatorCurrentTokenContextCarriesSessionGenerationGate() async throws {
        let userCore = UserCore.shared
        await userCore.clearSession()
        await userCore.update(token: Token(
            token: "current-token",
            expiresAt: Date(timeIntervalSince1970: 4_102_444_800)
        ))
        let coordinator = AppAuthSessionCoordinator(userCore: userCore) {
            jwtDetail(token: "unexpected-refresh", expiresAtUnixSeconds: 4_102_448_400)
        }

        let context = try await coordinator.currentAccessTokenContext()
        let sessionGeneration = await userCore.sessionGeneration()

        XCTAssertEqual(context.accessToken, "current-token")
        XCTAssertEqual(context.failureReportGate?.takeSessionGeneration(), sessionGeneration)
        await userCore.clearSession()
    }

    func testAppAuthSessionCoordinatorInvalidatedFailureGateDoesNotClearCurrentSession() async throws {
        let userCore = UserCore.shared
        await userCore.clearSession()
        await userCore.update(token: Token(
            token: "current-token",
            expiresAt: Date(timeIntervalSince1970: 4_102_444_800)
        ))
        let coordinator = AppAuthSessionCoordinator(userCore: userCore) {
            jwtDetail(token: "unexpected-refresh", expiresAtUnixSeconds: 4_102_448_400)
        }
        let gate = TokenRefreshFailureReportGate()
        gate.bindSessionIfUnset(epoch: 0, generation: await userCore.sessionGeneration())
        XCTAssertTrue(gate.markReportedIfNeeded())
        gate.invalidateSessionBinding()

        await coordinator.handleRefreshFailure(failureReportGate: gate)

        let storedToken = await userCore.currentToken()?.token
        let loginRequired = await userCore.loginRequired()
        XCTAssertEqual(storedToken, "current-token")
        XCTAssertFalse(loginRequired)
        await userCore.clearSession()
    }

    func testAppAuthSessionCoordinatorRefreshableCurrentTokenRaceDoesNotReturnStaleTokenWhenLoginRequired() async throws {
        let userCore = UserCore.shared
        await userCore.clearSession()
        await userCore.update(token: Token(
            token: "stale-token",
            expiresAt: Date(timeIntervalSince1970: 4_102_444_800)
        ))
        let snapshotStarted = AsyncGate()
        let releaseSnapshot = AsyncGate()
        let coordinator = AppAuthSessionCoordinator(
            userCore: userCore,
            beforeCurrentTokenContextSnapshotForTesting: {
                await snapshotStarted.open()
                await releaseSnapshot.wait()
            }
        ) {
            jwtDetail(token: "unexpected-token", expiresAtUnixSeconds: 4_102_448_400)
        }
        let tokenRequest = Task {
            try await coordinator.accessTokenContext(policy: .reuseIfValid)
        }

        do {
            guard await XCTAssertGateOpens(
                snapshotStarted,
                "Refreshable current-token access should revalidate UserCore before returning"
            ) else {
                await releaseSnapshot.open()
                tokenRequest.cancel()
                _ = await tokenRequest.result
                await userCore.clearSession()
                return
            }

            await userCore.setLoginVC()
            await releaseSnapshot.open()
            await XCTAssertThrowsErrorAsync({
                _ = try await tokenRequest.value
            }) { error in
                guard case NetworkError.invalidRequest(let reason) = error else {
                    XCTFail("Expected invalidRequest, got \(error)")
                    return
                }
                XCTAssertTrue(reason.contains("current access token"))
            }
            let storedToken = await userCore.currentToken()
            let loginRequired = await userCore.loginRequired()
            XCTAssertNil(storedToken)
            XCTAssertTrue(loginRequired)
            await userCore.clearSession()
        } catch {
            await releaseSnapshot.open()
            tokenRequest.cancel()
            _ = await tokenRequest.result
            await userCore.clearSession()
            throw error
        }
    }

    func testAppAuthSessionCoordinatorRefreshableCurrentTokenRaceRefreshesExpiredReplacementToken() async throws {
        let userCore = UserCore.shared
        await userCore.clearSession()
        await userCore.update(token: Token(
            token: "initial-valid-token",
            expiresAt: Date(timeIntervalSince1970: 4_102_444_800)
        ))
        let snapshotStarted = AsyncGate()
        let releaseSnapshot = AsyncGate()
        let loadCalls = ProtectedCounter()
        let coordinator = AppAuthSessionCoordinator(
            userCore: userCore,
            beforeCurrentTokenContextSnapshotForTesting: {
                await snapshotStarted.open()
                await releaseSnapshot.wait()
            }
        ) {
            await loadCalls.increment()
            return jwtDetail(token: "refreshed-token", expiresAtUnixSeconds: 4_102_448_400)
        }
        let tokenRequest = Task {
            try await coordinator.accessTokenContext(policy: .reuseIfValid)
        }

        do {
            guard await XCTAssertGateOpens(
                snapshotStarted,
                "Refreshable current-token access should inspect the replacement token before returning"
            ) else {
                await releaseSnapshot.open()
                tokenRequest.cancel()
                _ = await tokenRequest.result
                await userCore.clearSession()
                return
            }

            await userCore.update(token: Token(
                token: "replacement-expired-token",
                expiresAt: Date(timeIntervalSince1970: 1)
            ))
            await releaseSnapshot.open()

            let context = try await tokenRequest.value
            XCTAssertEqual(context.accessToken, "refreshed-token")
            let storedToken = await userCore.currentToken()?.token
            let loadCallCount = await loadCalls.value
            XCTAssertEqual(storedToken, "refreshed-token")
            XCTAssertEqual(loadCallCount, 1)
            await userCore.clearSession()
        } catch {
            await releaseSnapshot.open()
            tokenRequest.cancel()
            _ = await tokenRequest.result
            await userCore.clearSession()
            throw error
        }
    }

    func testAppAuthSessionCoordinatorRefreshedTokenRaceDoesNotReturnTokenWhenLoginRequired() async throws {
        let userCore = UserCore.shared
        await userCore.clearSession()
        await userCore.update(token: Token(
            token: "expired-token",
            expiresAt: Date(timeIntervalSince1970: 1)
        ))
        let snapshotStarted = AsyncGate()
        let releaseSnapshot = AsyncGate()
        let coordinator = AppAuthSessionCoordinator(
            userCore: userCore,
            beforeCurrentTokenContextSnapshotForTesting: {
                await snapshotStarted.open()
                await releaseSnapshot.wait()
            }
        ) {
            jwtDetail(token: "refreshed-token", expiresAtUnixSeconds: 4_102_448_400)
        }
        let tokenRequest = Task {
            try await coordinator.accessTokenContext(policy: .forceRefresh)
        }

        do {
            guard await XCTAssertGateOpens(
                snapshotStarted,
                "Refreshed token access should revalidate UserCore before returning"
            ) else {
                await releaseSnapshot.open()
                tokenRequest.cancel()
                _ = await tokenRequest.result
                await userCore.clearSession()
                return
            }

            await userCore.setLoginVC()
            await releaseSnapshot.open()
            await XCTAssertThrowsErrorAsync({
                _ = try await tokenRequest.value
            }) { error in
                guard case NetworkError.invalidRequest(let reason) = error else {
                    XCTFail("Expected invalidRequest, got \(error)")
                    return
                }
                XCTAssertTrue(reason.contains("current access token"))
            }
            let storedToken = await userCore.currentToken()
            let loginRequired = await userCore.loginRequired()
            XCTAssertNil(storedToken)
            XCTAssertTrue(loginRequired)
            await userCore.clearSession()
        } catch {
            await releaseSnapshot.open()
            tokenRequest.cancel()
            _ = await tokenRequest.result
            await userCore.clearSession()
            throw error
        }
    }

    func testAppAuthSessionCoordinatorRefreshedTokenRaceReturnsNewerLoginToken() async throws {
        let userCore = UserCore.shared
        await userCore.clearSession()
        await userCore.update(token: Token(
            token: "expired-token",
            expiresAt: Date(timeIntervalSince1970: 1)
        ))
        let snapshotStarted = AsyncGate()
        let releaseSnapshot = AsyncGate()
        let refreshGate = FailureReportGateBox()
        let coordinator = AppAuthSessionCoordinator(
            userCore: userCore,
            beforeCurrentTokenContextSnapshotForTesting: {
                await snapshotStarted.open()
                await releaseSnapshot.wait()
            }
        ) {
            refreshGate.store(TokenRefreshFailureReportGate.current)
            return jwtDetail(token: "refreshed-token", expiresAtUnixSeconds: 4_102_448_400)
        }
        let tokenRequest = Task {
            try await coordinator.accessTokenContext(policy: .forceRefresh)
        }

        do {
            guard await XCTAssertGateOpens(
                snapshotStarted,
                "Refreshed token access should inspect newer local login before returning"
            ) else {
                await releaseSnapshot.open()
                tokenRequest.cancel()
                _ = await tokenRequest.result
                await userCore.clearSession()
                return
            }

            await userCore.update(token: Token(
                token: "newer-login-token",
                expiresAt: Date(timeIntervalSince1970: 4_102_448_400)
            ))
            await releaseSnapshot.open()

            let context = try await tokenRequest.value
            let storedToken = await userCore.currentToken()?.token
            XCTAssertEqual(context.accessToken, "newer-login-token")
            XCTAssertEqual(storedToken, "newer-login-token")
            XCTAssertNotNil(refreshGate.value)
            XCTAssertFalse(context.failureReportGate === refreshGate.value)
            let sessionGeneration = await userCore.sessionGeneration()
            XCTAssertEqual(
                context.failureReportGate?.takeSessionGeneration(),
                sessionGeneration
            )
            await userCore.clearSession()
        } catch {
            await releaseSnapshot.open()
            tokenRequest.cancel()
            _ = await tokenRequest.result
            await userCore.clearSession()
            throw error
        }
    }

    func testAppAuthSessionCoordinatorRequiresLoginWhenProtectedCurrentTokenIsMissing() async throws {
        let userCore = UserCore.shared
        await userCore.clearSession()
        let coordinator = AppAuthSessionCoordinator(userCore: userCore) {
            jwtDetail(token: "unexpected-refresh", expiresAtUnixSeconds: 4_102_444_800)
        }

        do {
            await XCTAssertThrowsErrorAsync({
                try await coordinator.currentAccessTokenContext()
            }) { error in
                guard case NetworkError.invalidRequest(let reason) = error else {
                    XCTFail("Expected invalidRequest, got \(error)")
                    return
                }
                XCTAssertTrue(reason.contains("current access token"))
            }

            let storedToken = await userCore.currentToken()
            let loginRequired = await userCore.loginRequired()
            XCTAssertNil(storedToken)
            XCTAssertTrue(loginRequired)
            await userCore.clearSession()
        } catch {
            await userCore.clearSession()
            throw error
        }
    }

    func testMissingProtectedTokenCleanupCannotCrossCoordinatorClose() async throws {
        let userCore = UserCore.shared
        await userCore.clearSession()
        let clearAdmitted = AsyncGate()
        let releaseClear = AsyncGate()
        let coordinator = AppAuthSessionCoordinator(
            userCore: userCore,
            beforeRefreshFailureClearForTesting: {
                await clearAdmitted.open()
                await releaseClear.wait()
            }
        ) {
            jwtDetail(token: "unexpected-refresh", expiresAtUnixSeconds: 4_102_444_800)
        }
        let tokenRequest = Task {
            try await coordinator.currentAccessTokenContext()
        }

        guard await XCTAssertGateOpens(
            clearAdmitted,
            "Missing-token cleanup should be admitted before close"
        ) else {
            await releaseClear.open()
            tokenRequest.cancel()
            _ = await tokenRequest.result
            await userCore.clearSession()
            return
        }

        coordinator.close()
        await releaseClear.open()
        await XCTAssertThrowsErrorAsync({
            _ = try await tokenRequest.value
        }) { error in
            XCTAssertTrue(error is CancellationError, "Expected CancellationError, got \(error)")
        }

        let snapshot = await userCore.currentTokenSnapshot()
        XCTAssertNil(snapshot.token)
        XCTAssertFalse(snapshot.loginRequired)
        await userCore.clearSession()
    }

    func testAppAuthSessionCoordinatorMissingProtectedTokenReportsLoginRequiredOnce() async throws {
        let userCore = UserCore.shared
        await userCore.clearSession()
        let coordinator = AppAuthSessionCoordinator(userCore: userCore) {
            jwtDetail(token: "unexpected-refresh", expiresAtUnixSeconds: 4_102_444_800)
        }

        do {
            for _ in 0..<2 {
                await XCTAssertThrowsErrorAsync({
                    try await coordinator.currentAccessTokenContext()
                }) { error in
                    guard case NetworkError.invalidRequest(let reason) = error else {
                        XCTFail("Expected invalidRequest, got \(error)")
                        return
                    }
                    XCTAssertTrue(reason.contains("current access token"))
                }
            }

            let storedToken = await userCore.currentToken()
            let loginRequired = await userCore.loginRequired()
            XCTAssertNil(storedToken)
            XCTAssertTrue(loginRequired)
            await userCore.clearSession()
        } catch {
            await userCore.clearSession()
            throw error
        }
    }

    func testAppAuthSessionCoordinatorMissingProtectedTokenDoesNotClearNewerLogin() async throws {
        let userCore = UserCore.shared
        await userCore.clearSession()
        let missingTokenObserved = AsyncGate()
        let releaseFailureReport = AsyncGate()
        let coordinator = AppAuthSessionCoordinator(
            userCore: userCore,
            beforeMissingCurrentTokenFailureReportForTesting: {
                await missingTokenObserved.open()
                await releaseFailureReport.wait()
            }
        ) {
            jwtDetail(token: "unexpected-refresh", expiresAtUnixSeconds: 4_102_444_800)
        }
        let tokenRequest = Task {
            try await coordinator.currentAccessTokenContext()
        }

        do {
            guard await XCTAssertGateOpens(
                missingTokenObserved,
                "Protected no-token path should suspend before reporting refresh failure"
            ) else {
                await releaseFailureReport.open()
                tokenRequest.cancel()
                _ = await tokenRequest.result
                await userCore.clearSession()
                return
            }

            await userCore.update(token: Token(token: "new-login", expiresAt: Date(timeIntervalSince1970: 4_102_444_800)))
            await releaseFailureReport.open()
            await XCTAssertThrowsErrorAsync({
                _ = try await tokenRequest.value
            }) { error in
                guard case NetworkError.invalidRequest = error else {
                    XCTFail("Expected invalidRequest, got \(error)")
                    return
                }
            }

            let storedToken = await userCore.currentToken()?.token
            let loginRequired = await userCore.loginRequired()
            XCTAssertEqual(storedToken, "new-login")
            XCTAssertFalse(loginRequired)
            await userCore.clearSession()
        } catch {
            await releaseFailureReport.open()
            tokenRequest.cancel()
            _ = await tokenRequest.result
            await userCore.clearSession()
            throw error
        }
    }

    func testMissingProtectedTokenNewerLoginNoOpDoesNotPublishAuthoritativeFailure() async throws {
        let userCore = UserCore.shared
        await userCore.clearSession()
        let cleanupStarted = AsyncGate()
        let releaseCleanup = AsyncGate()
        let arbiter = NetworkRequestAuthoritativeFailureArbiter()
        let coordinator = AppAuthSessionCoordinator(
            userCore: userCore,
            beforeRefreshFailureClearForTesting: {
                await cleanupStarted.open()
                await releaseCleanup.wait()
            }
        ) {
            jwtDetail(token: "unexpected-refresh", expiresAtUnixSeconds: 4_102_444_800)
        }
        let tokenRequest = Task {
            try await NetworkRequestAuthoritativeFailureArbiter.$current.withValue(arbiter) {
                try await coordinator.currentAccessTokenContext()
            }
        }

        guard await XCTAssertGateOpens(
            cleanupStarted,
            "Missing-token cleanup should be admitted before replacing the session"
        ) else {
            await releaseCleanup.open()
            tokenRequest.cancel()
            _ = await tokenRequest.result
            await userCore.clearSession()
            return
        }

        await userCore.update(token: Token(
            token: "new-login",
            expiresAt: Date(timeIntervalSince1970: 4_102_444_800)
        ))
        await releaseCleanup.open()
        await XCTAssertThrowsErrorAsync({
            _ = try await tokenRequest.value
        }) { error in
            guard case NetworkError.invalidRequest = error else {
                return XCTFail("Expected invalidRequest, got \(error)")
            }
        }

        XCTAssertNil(arbiter.failure)
        let snapshot = await userCore.currentTokenSnapshot()
        XCTAssertEqual(snapshot.token?.token, "new-login")
        XCTAssertFalse(snapshot.loginRequired)
        await userCore.clearSession()
    }

    func testMissingProtectedTokenPublicationWaitsForOverlappingClearAggregate() async throws {
        let userCore = UserCore.shared
        await userCore.clearSession()
        let initialGeneration = await userCore.sessionGeneration()
        let firstClearStarted = AsyncGate()
        let releaseFirstClear = AsyncGate()
        let secondClearStarted = AsyncGate()
        let releaseSecondClear = AsyncGate()
        let missingTokenCompleted = AsyncGate()
        let clearAttempts = ProtectedCounter()
        let arbiter = NetworkRequestAuthoritativeFailureArbiter()
        let coordinator = AppAuthSessionCoordinator(
            userCore: userCore,
            beforeRefreshFailureClearForTesting: {
                await clearAttempts.increment()
                if await clearAttempts.value == 1 {
                    await firstClearStarted.open()
                    await releaseFirstClear.wait()
                } else {
                    await secondClearStarted.open()
                    await releaseSecondClear.wait()
                }
            }
        ) {
            jwtDetail(token: "unexpected-refresh", expiresAtUnixSeconds: 4_102_444_800)
        }
        let lease = try coordinator.acquireNetworkRequestEpochLease()
        let initialEpoch = lease.epoch.rawValue
        lease.finish()
        let missingTokenRequest = Task {
            let result = await Task {
                try await NetworkRequestAuthoritativeFailureArbiter.$current.withValue(arbiter) {
                    try await coordinator.currentAccessTokenContext()
                }
            }.result
            await missingTokenCompleted.open()
            return result
        }

        guard await XCTAssertGateOpens(
            firstClearStarted,
            "Missing-token cleanup should establish the aggregate clear"
        ) else {
            await releaseFirstClear.open()
            _ = await missingTokenRequest.result
            await userCore.clearSession()
            return
        }
        await userCore.update(token: Token(
            token: "new-login",
            expiresAt: Date(timeIntervalSince1970: 4_102_444_800)
        ))
        let replacementGeneration = await userCore.sessionGeneration()
        XCTAssertNotEqual(replacementGeneration, initialGeneration)
        let failureGate = TokenRefreshFailureReportGate()
        failureGate.bindSessionIfUnset(epoch: initialEpoch, generation: replacementGeneration)
        XCTAssertTrue(failureGate.markReportedIfNeeded())
        let overlappingFailure = Task {
            await coordinator.handleRefreshFailure(failureReportGate: failureGate)
        }

        guard await XCTAssertGateOpens(
            secondClearStarted,
            "The replacement generation should join the pending clear"
        ) else {
            await releaseFirstClear.open()
            await releaseSecondClear.open()
            _ = await overlappingFailure.result
            _ = await missingTokenRequest.result
            await userCore.clearSession()
            return
        }

        await releaseFirstClear.open()
        let completedBeforeAggregate = await missingTokenCompleted.wait(timeoutNanoseconds: 100_000_000)
        XCTAssertFalse(
            completedBeforeAggregate,
            "Publication must wait for the aggregate clear outcome"
        )
        XCTAssertNil(arbiter.failure)

        await releaseSecondClear.open()
        await overlappingFailure.value
        let missingTokenResult = await missingTokenRequest.value
        guard case .failure(let error) = missingTokenResult,
              case NetworkError.invalidRequest = error else {
            await userCore.clearSession()
            return XCTFail("Expected missing-token invalidRequest after aggregate completion")
        }
        XCTAssertNotNil(arbiter.failure)
        let snapshot = await userCore.currentTokenSnapshot()
        XCTAssertNil(snapshot.token)
        XCTAssertTrue(snapshot.loginRequired)
        await userCore.clearSession()
    }

    func testAppAuthSessionCoordinatorCancellationBeforeMissingProtectedTokenReportDoesNotRequireLogin() async throws {
        let userCore = UserCore.shared
        await userCore.clearSession()
        let missingTokenObserved = AsyncGate()
        let releaseFailureReport = AsyncGate()
        let coordinator = AppAuthSessionCoordinator(
            userCore: userCore,
            beforeMissingCurrentTokenFailureReportForTesting: {
                await missingTokenObserved.open()
                await releaseFailureReport.wait()
            }
        ) {
            jwtDetail(token: "unexpected-refresh", expiresAtUnixSeconds: 4_102_444_800)
        }
        let tokenRequest = Task {
            try await coordinator.currentAccessTokenContext()
        }

        do {
            guard await XCTAssertGateOpens(
                missingTokenObserved,
                "Protected no-token path should suspend before reporting refresh failure"
            ) else {
                await releaseFailureReport.open()
                tokenRequest.cancel()
                _ = await tokenRequest.result
                await userCore.clearSession()
                return
            }

            tokenRequest.cancel()
            await releaseFailureReport.open()
            await XCTAssertThrowsErrorAsync({
                _ = try await tokenRequest.value
            }) { error in
                XCTAssertTrue(error is CancellationError, "Expected CancellationError, got \(error)")
            }

            let storedToken = await userCore.currentToken()
            let loginRequired = await userCore.loginRequired()
            XCTAssertNil(storedToken)
            XCTAssertFalse(loginRequired)
            await userCore.clearSession()
        } catch {
            await releaseFailureReport.open()
            tokenRequest.cancel()
            _ = await tokenRequest.result
            await userCore.clearSession()
            throw error
        }
    }

    func testMissingProtectedTokenCancellationWhileWaitingForTransitionOwnerReturnsPromptly() async throws {
        let userCore = UserCore.shared
        await userCore.clearSession()
        let transitionOwnerStarted = AsyncGate()
        let releaseTransitionOwner = AsyncGate()
        let missingTokenWaiterRegistered = AsyncGate()
        let missingTokenCompleted = AsyncGate()
        let coordinator = AppAuthSessionCoordinator(
            userCore: userCore,
            beforeUserCoreUpdateForTesting: {
                await transitionOwnerStarted.open()
                await releaseTransitionOwner.wait()
            },
            sessionTransitionWaiterRegisteredForTesting: {
                Task { await missingTokenWaiterRegistered.open() }
            }
        ) {
            jwtDetail(token: "unexpected-refresh", expiresAtUnixSeconds: 4_102_444_800)
        }
        let transitionOwner = Task {
            try await coordinator.beginAuthSessionCommit()
        }

        guard await XCTAssertGateOpens(
            transitionOwnerStarted,
            "Auth-session transition should hold the transition permit"
        ) else {
            await releaseTransitionOwner.open()
            _ = await transitionOwner.result
            await userCore.clearSession()
            return
        }
        let missingTokenRequest = Task {
            try await coordinator.currentAccessTokenContext()
        }
        guard await XCTAssertGateOpens(
            missingTokenWaiterRegistered,
            "Missing-token cleanup should queue behind the transition owner"
        ) else {
            missingTokenRequest.cancel()
            await releaseTransitionOwner.open()
            _ = await transitionOwner.result
            _ = await missingTokenRequest.result
            await userCore.clearSession()
            return
        }
        let completion = Task {
            let outcome: CancellationWaitOutcome
            do {
                _ = try await missingTokenRequest.value
                outcome = .completed
            } catch is CancellationError {
                outcome = .cancelled
            } catch {
                outcome = .otherError
            }
            await missingTokenCompleted.open()
            return outcome
        }

        missingTokenRequest.cancel()
        let returnedPromptly = await missingTokenCompleted.wait(timeoutNanoseconds: 200_000_000)
        XCTAssertTrue(returnedPromptly, "Cancellation must not wait for the transition owner")
        if returnedPromptly {
            let outcome = await completion.value
            XCTAssertEqual(outcome, .cancelled)
        }
        let snapshotBeforeOwnerRelease = await userCore.currentTokenSnapshot()
        XCTAssertNil(snapshotBeforeOwnerRelease.token)
        XCTAssertFalse(snapshotBeforeOwnerRelease.loginRequired)

        await releaseTransitionOwner.open()
        _ = await transitionOwner.result
        if !returnedPromptly {
            let outcome = await completion.value
            XCTAssertEqual(outcome, .cancelled)
        }
        await userCore.clearSession()
    }

    func testCancelledMissingTokenExistingPendingClearBranchIsStateNeutralBeforeAdmission() async throws {
        let userCore = UserCore.shared
        await userCore.clearSession()
        let firstClearStarted = AsyncGate()
        let releaseFirstClear = AsyncGate()
        let missingTokenAdmissionStarted = AsyncGate()
        let releaseMissingTokenAdmission = AsyncGate()
        let coordinator = AppAuthSessionCoordinator(
            userCore: userCore,
            beforeRefreshFailureClearForTesting: {
                await firstClearStarted.open()
                await releaseFirstClear.wait()
            },
            beforeExistingPendingRefreshFailureGenerationCaptureForTesting: {
                await missingTokenAdmissionStarted.open()
                await releaseMissingTokenAdmission.wait()
            }
        ) {
            jwtDetail(token: "unexpected-refresh", expiresAtUnixSeconds: 4_102_444_800)
        }
        let firstClear = Task {
            await coordinator.handleRefreshFailure()
        }

        guard await XCTAssertGateOpens(
            firstClearStarted,
            "First refresh failure should establish a pending clear"
        ) else {
            await releaseFirstClear.open()
            _ = await firstClear.result
            await userCore.clearSession()
            return
        }
        let stateBeforeMissingToken = try appAuthSessionCoordinatorRefreshFailureState(for: coordinator)
        let missingTokenRequest = Task {
            try await coordinator.currentAccessTokenContext()
        }
        guard await XCTAssertGateOpens(
            missingTokenAdmissionStarted,
            "Missing-token cleanup should pause before joining the pending clear"
        ) else {
            missingTokenRequest.cancel()
            await releaseMissingTokenAdmission.open()
            await releaseFirstClear.open()
            _ = await missingTokenRequest.result
            _ = await firstClear.result
            await userCore.clearSession()
            return
        }

        missingTokenRequest.cancel()
        await releaseMissingTokenAdmission.open()
        await XCTAssertThrowsErrorAsync({
            _ = try await missingTokenRequest.value
        }) { error in
            XCTAssertTrue(error is CancellationError, "Expected CancellationError, got \(error)")
        }

        let stateAfterCancellation = try appAuthSessionCoordinatorRefreshFailureState(for: coordinator)
        XCTAssertEqual(stateAfterCancellation.refreshGeneration, stateBeforeMissingToken.refreshGeneration)
        XCTAssertEqual(stateAfterCancellation.activeParticipantCount, stateBeforeMissingToken.activeParticipantCount)
        XCTAssertEqual(stateAfterCancellation.stagedSessionCount, stateBeforeMissingToken.stagedSessionCount)
        let snapshotBeforeFirstClearRelease = await userCore.currentTokenSnapshot()
        XCTAssertNil(snapshotBeforeFirstClearRelease.token)
        XCTAssertFalse(snapshotBeforeFirstClearRelease.loginRequired)

        await releaseFirstClear.open()
        await firstClear.value
        await userCore.clearSession()
    }

    func testAppAuthSessionCoordinatorCancellationInMissingTokenAdmissionSnapshotWindowDoesNotRequireLogin() async throws {
        let userCore = UserCore.shared
        await userCore.clearSession()
        let snapshotStarted = AsyncGate()
        let releaseSnapshot = AsyncGate()
        let loginReachedUserCoreUpdate = AsyncGate()
        let releaseLogin = AsyncGate()
        let transitionWaiterRegistered = AsyncGate()
        let transitionWaiterResumed = AsyncGate()
        let tokenRequestCompleted = AsyncGate()
        let coordinator = AppAuthSessionCoordinator(
            userCore: userCore,
            beforeNewRefreshFailureGenerationCaptureForTesting: {
                await snapshotStarted.open()
                await releaseSnapshot.wait()
            },
            beforeUserCoreUpdateForTesting: {
                await loginReachedUserCoreUpdate.open()
                await releaseLogin.wait()
            },
            sessionTransitionWaiterRegisteredForTesting: {
                Task { await transitionWaiterRegistered.open() }
            },
            sessionTransitionWaiterResumedForTesting: {
                Task { await transitionWaiterResumed.open() }
            }
        ) {
            jwtDetail(token: "unexpected-refresh", expiresAtUnixSeconds: 4_102_444_800)
        }
        let tokenRequest = Task {
            try await coordinator.currentAccessTokenContext()
        }
        let tokenRequestCompletion = Task {
            let result = await tokenRequest.result
            await tokenRequestCompleted.open()
            return result
        }

        guard await XCTAssertGateOpens(
            snapshotStarted,
            "Missing-token cleanup should pause before its admission snapshot"
        ) else {
            await releaseSnapshot.open()
            await releaseLogin.open()
            tokenRequest.cancel()
            _ = await tokenRequest.result
            await userCore.clearSession()
            return
        }

        let transitionWaiter = Task {
            try await coordinator.beginAuthSessionCommit()
        }
        guard await XCTAssertGateOpens(
            transitionWaiterRegistered,
            "A second transition should queue behind missing-token cleanup"
        ) else {
            await releaseSnapshot.open()
            await releaseLogin.open()
            tokenRequest.cancel()
            transitionWaiter.cancel()
            _ = await tokenRequestCompletion.result
            _ = await transitionWaiter.result
            await userCore.clearSession()
            return
        }

        tokenRequest.cancel()
        let returnedPromptly = await tokenRequestCompleted.wait(timeoutNanoseconds: 200_000_000)
        XCTAssertTrue(returnedPromptly, "Cancellation must return while the snapshot hook remains blocked")
        if returnedPromptly {
            guard case .failure(let error) = await tokenRequestCompletion.value else {
                await releaseSnapshot.open()
                await releaseLogin.open()
                transitionWaiter.cancel()
                _ = await transitionWaiter.result
                await userCore.clearSession()
                return XCTFail("Expected missing-token cancellation")
            }
            XCTAssertTrue(error is CancellationError, "Expected CancellationError, got \(error)")
        }

        guard await XCTAssertGateOpens(
            loginReachedUserCoreUpdate,
            "Queued login should pause before its UserCore write"
        ) else {
            await releaseSnapshot.open()
            await releaseLogin.open()
            tokenRequest.cancel()
            transitionWaiter.cancel()
            _ = await tokenRequestCompletion.result
            _ = await transitionWaiter.result
            await userCore.clearSession()
            return
        }
        let snapshotWhileBlocked = await userCore.currentTokenSnapshot()
        XCTAssertNil(snapshotWhileBlocked.token)
        XCTAssertFalse(snapshotWhileBlocked.loginRequired)

        await releaseSnapshot.open()
        await releaseLogin.open()
        if !returnedPromptly {
            guard case .failure(let error) = await tokenRequestCompletion.value else {
                await releaseSnapshot.open()
                await releaseLogin.open()
                transitionWaiter.cancel()
                _ = await transitionWaiter.result
                await userCore.clearSession()
                return XCTFail("Expected missing-token cancellation")
            }
            XCTAssertTrue(error is CancellationError, "Expected CancellationError, got \(error)")
        }
        let waiterWasResumed = await transitionWaiterResumed.wait(timeoutNanoseconds: 200_000_000)
        XCTAssertTrue(
            waiterWasResumed,
            "Cancelled cleanup must release its transition ownership"
        )
        _ = try await transitionWaiter.value
        XCTAssertFalse(try appAuthSessionTransitionInProgress(for: coordinator))

        let finalSnapshot = await userCore.currentTokenSnapshot()
        XCTAssertNil(finalSnapshot.token)
        XCTAssertTrue(finalSnapshot.loginRequired)
        await userCore.clearSession()
    }

    func testAppAuthSessionCoordinatorCancellationAfterMissingProtectedTokenCleanupAdmissionRequiresLogin() async throws {
        let userCore = UserCore.shared
        await userCore.clearSession()
        let cleanupAdmitted = AsyncGate()
        let releaseCleanup = AsyncGate()
        let coordinator = AppAuthSessionCoordinator(
            userCore: userCore,
            beforeRefreshFailureClearForTesting: {
                await cleanupAdmitted.open()
                await releaseCleanup.wait()
            }
        ) {
            jwtDetail(token: "unexpected-refresh", expiresAtUnixSeconds: 4_102_444_800)
        }
        let tokenRequest = Task {
            try await coordinator.currentAccessTokenContext()
        }

        guard await XCTAssertGateOpens(
            cleanupAdmitted,
            "Missing-token cleanup should be admitted before cancellation"
        ) else {
            await releaseCleanup.open()
            tokenRequest.cancel()
            _ = await tokenRequest.result
            await userCore.clearSession()
            return
        }

        tokenRequest.cancel()
        await releaseCleanup.open()
        await XCTAssertThrowsErrorAsync({
            _ = try await tokenRequest.value
        }) { error in
            XCTAssertTrue(error is CancellationError, "Expected CancellationError, got \(error)")
        }

        let snapshot = await userCore.currentTokenSnapshot()
        XCTAssertNil(snapshot.token)
        XCTAssertTrue(snapshot.loginRequired)
        await userCore.clearSession()
    }

    func testAppAuthSessionCoordinatorRejectsStaleRefreshCommitAfterExternalSessionChange() async throws {
        let userCore = UserCore.shared
        await userCore.clearSession()
        await userCore.update(token: Token(
            token: "original-token",
            expiresAt: Date(timeIntervalSince1970: 4_102_444_800)
        ))
        let coordinator = AppAuthSessionCoordinator(userCore: userCore) {
            jwtDetail(token: "refreshed-token", expiresAtUnixSeconds: 4_102_448_400)
        }

        do {
            let result = try await coordinator.loadRefreshedSession()
            await userCore.update(token: Token(
                token: "external-token",
                expiresAt: Date(timeIntervalSince1970: 4_102_452_000)
            ))

            await XCTAssertThrowsErrorAsync({
                try await coordinator.commitRefreshedSession(result)
            }) { error in
                XCTAssertEqual(error as? AppAuthSessionCoordinatorError, .staleRefreshCommit)
            }
            let storedToken = await userCore.currentToken()?.token
            XCTAssertEqual(storedToken, "external-token")
            await userCore.clearSession()
        } catch {
            await userCore.clearSession()
            throw error
        }
    }

    func testAppAuthSessionCoordinatorRejectsStaleRefreshCommitWhenSessionChangesWhileLoaderIsInFlight() async throws {
        let userCore = UserCore.shared
        await userCore.clearSession()
        await userCore.update(token: Token(
            token: "original-token",
            expiresAt: Date(timeIntervalSince1970: 4_102_444_800)
        ))
        let loaderStarted = AsyncGate()
        let releaseLoader = AsyncGate()
        let coordinator = AppAuthSessionCoordinator(userCore: userCore) {
            await loaderStarted.open()
            await releaseLoader.wait()
            return jwtDetail(token: "refreshed-token", expiresAtUnixSeconds: 4_102_448_400)
        }
        let loadTask = Task {
            try await coordinator.loadRefreshedSession()
        }

        do {
            await loaderStarted.wait()
            await userCore.update(token: Token(
                token: "external-token",
                expiresAt: Date(timeIntervalSince1970: 4_102_452_000)
            ))
            await releaseLoader.open()
            let result = try await loadTask.value

            await XCTAssertThrowsErrorAsync({
                try await coordinator.commitRefreshedSession(result)
            }) { error in
                XCTAssertEqual(error as? AppAuthSessionCoordinatorError, .staleRefreshCommit)
            }
            let storedToken = await userCore.currentToken()?.token
            XCTAssertEqual(storedToken, "external-token")
            await userCore.clearSession()
        } catch {
            await releaseLoader.open()
            loadTask.cancel()
            _ = try? await loadTask.value
            await userCore.clearSession()
            throw error
        }
    }

    func testAppAuthSessionCoordinatorDiscardAfterCommitIsNoOp() async throws {
        let userCore = UserCore.shared
        await userCore.clearSession()
        let token = jwtDetail(token: "committed-token", expiresAtUnixSeconds: 4_102_444_800)
        let coordinator = AppAuthSessionCoordinator(userCore: userCore) {
            token
        }

        do {
            let result = try await coordinator.loadRefreshedSession()
            try await coordinator.commitRefreshedSession(result)

            await coordinator.discardLoadedSession(result)

            let storedToken = await userCore.currentToken()?.token
            XCTAssertEqual(storedToken, "committed-token")
            await userCore.clearSession()
        } catch {
            await userCore.clearSession()
            throw error
        }
    }

    func testAppAuthSessionCoordinatorRejectsNilRefreshIDCommit() async throws {
        let userCore = UserCore.shared
        await userCore.clearSession()
        let coordinator = AppAuthSessionCoordinator(userCore: userCore) {
            jwtDetail(token: "unused-token", expiresAtUnixSeconds: 4_102_444_800)
        }

        do {
            await XCTAssertThrowsErrorAsync({
                try await coordinator.commitRefreshedSession(
                    AuthSessionRefreshResult(accessToken: "orphan-token")
                )
            }) { error in
                XCTAssertEqual(error as? AppAuthSessionCoordinatorError, .staleRefreshCommit)
            }
            let storedToken = await userCore.currentToken()
            XCTAssertNil(storedToken)
            await userCore.clearSession()
        } catch {
            await userCore.clearSession()
            throw error
        }
    }

    func testAppAuthSessionCoordinatorDiscardMakesLoadedRefreshCommitStale() async throws {
        let userCore = UserCore.shared
        await userCore.clearSession()
        let token = jwtDetail(token: "discarded-token", expiresAtUnixSeconds: 4_102_444_800)
        let coordinator = AppAuthSessionCoordinator(userCore: userCore) {
            token
        }

        do {
            let result = try await coordinator.loadRefreshedSession()

            await coordinator.discardLoadedSession(result)

            await XCTAssertThrowsErrorAsync({
                try await coordinator.commitRefreshedSession(result)
            }) { error in
                XCTAssertEqual(error as? AppAuthSessionCoordinatorError, .staleRefreshCommit)
            }
            let storedToken = await userCore.currentToken()
            XCTAssertNil(storedToken)
            await userCore.clearSession()
        } catch {
            await userCore.clearSession()
            throw error
        }
    }

    func testAppAuthSessionCoordinatorRejectsCommitThatRacesAfterRefreshFailureCleanup() async throws {
        let userCore = UserCore.shared
        await userCore.update(token: Token(token: "original", expiresAt: Date(timeIntervalSince1970: 4_102_444_800)))
        let commitReachedWrite = AsyncGate()
        let releaseCommit = AsyncGate()
        let coordinator = AppAuthSessionCoordinator(
            userCore: userCore,
            beforeUserCoreUpdateForTesting: {
                await commitReachedWrite.open()
                await releaseCommit.wait()
            }
        ) {
            jwtDetail(token: "fresh", expiresAtUnixSeconds: 4_102_444_800)
        }
        let result = try await coordinator.loadRefreshedSession()
        let commit = Task {
            try await coordinator.commitRefreshedSession(result)
        }

        do {
            await commitReachedWrite.wait()

            await coordinator.handleRefreshFailure()
            await releaseCommit.open()

            await XCTAssertThrowsErrorAsync({
                try await commit.value
            }) { error in
                XCTAssertEqual(error as? AppAuthSessionCoordinatorError, .staleRefreshCommit)
            }
            let storedToken = await userCore.currentToken()
            XCTAssertNil(storedToken)
            await userCore.clearSession()
        } catch {
            await releaseCommit.open()
            commit.cancel()
            _ = try? await commit.value
            await userCore.clearSession()
            throw error
        }
    }

    func testAppAuthSessionCoordinatorPlainCloseDoesNotAbandonCommitThatAlreadyEnteredCoordinator() async throws {
        let userCore = UserCore.shared
        await userCore.clearSession()
        await userCore.update(token: Token(token: "original", expiresAt: Date(timeIntervalSince1970: 4_102_444_800)))
        let commitReachedWrite = AsyncGate()
        let releaseCommit = AsyncGate()
        let coordinator = AppAuthSessionCoordinator(
            userCore: userCore,
            beforeUserCoreUpdateForTesting: {
                await commitReachedWrite.open()
                await releaseCommit.wait()
            }
        ) {
            jwtDetail(token: "fresh", expiresAtUnixSeconds: 4_102_444_800)
        }
        let result = try await coordinator.loadRefreshedSession()
        let commit = Task {
            try await coordinator.commitRefreshedSession(result)
        }

        do {
            await commitReachedWrite.wait()

            coordinator.close()
            await releaseCommit.open()

            try await commit.value
            let storedToken = await userCore.currentToken()
            XCTAssertEqual("fresh", storedToken?.token)
            await userCore.clearSession()
        } catch {
            await releaseCommit.open()
            commit.cancel()
            _ = await commit.result
            await userCore.clearSession()
            throw error
        }
    }

    func testAppAuthSessionCoordinatorPlainCloseDoesNotAbandonRefreshWhoseLowLevelCommitAlreadyBegan() async throws {
        let userCore = UserCore.shared
        await userCore.clearSession()
        await userCore.update(token: Token(token: "original", expiresAt: Date(timeIntervalSince1970: 4_102_444_800)))
        let commitBegan = AsyncGate()
        let releaseAppCommit = AsyncGate()
        let refreshCoordinator = TokenRefreshCoordinator(
            afterBeginningCommit: {
                await commitBegan.open()
                await releaseAppCommit.wait()
            }
        )
        let coordinator = AppAuthSessionCoordinator(
            userCore: userCore,
            refreshCoordinator: refreshCoordinator
        ) {
            jwtDetail(token: "fresh", expiresAtUnixSeconds: 4_102_444_800)
        }
        let refresh = Task {
            try await coordinator.accessToken(policy: .forceRefresh)
        }

        do {
            guard await XCTAssertGateOpens(
                commitBegan,
                "Timed out waiting for low-level refresh commit authorization to begin."
            ) else {
                await releaseAppCommit.open()
                refresh.cancel()
                _ = await refresh.result
                await userCore.clearSession()
                return
            }

            coordinator.close()
            await releaseAppCommit.open()

            let token = try await refresh.value
            XCTAssertEqual("fresh", token.accessToken)
            let storedToken = await userCore.currentToken()
            XCTAssertEqual("fresh", storedToken?.token)
            XCTAssertEqual(try appAuthSessionCompletedAuthorizedCommitCount(for: coordinator), 0)
            await userCore.clearSession()
        } catch {
            await releaseAppCommit.open()
            refresh.cancel()
            _ = await refresh.result
            await userCore.clearSession()
            throw error
        }
    }

    func testAppAdapterRejectsRetiredSameIDAuthorizationForReplacementSession() async throws {
        let userCore = UserCore.shared
        await userCore.clearSession()
        await userCore.update(token: Token(
            token: "replacement-original",
            expiresAt: Date(timeIntervalSince1970: 4_102_444_800)
        ))
        let replacementCoordinator = AppAuthSessionCoordinator(userCore: userCore) {
            jwtDetail(token: "replacement-refresh", expiresAtUnixSeconds: 4_102_444_800)
        }
        let replacementScope = try appAuthSessionRefreshFlightObserver(for: replacementCoordinator)
        let replacementResult = try await replacementScope.session.loadRefreshedSession()
        let collidingRefreshID = try XCTUnwrap(replacementResult.refreshID)
        let originatingCommitBegan = AsyncGate()
        let releaseOriginatingCommit = AsyncGate()
        let originatingCommitCount = ProtectedCounter()
        let foreignAuthorizationAcceptedCount = ProtectedCounter()
        let retiredResult = AuthSessionRefreshResult(
            accessToken: "retired-refresh",
            refreshID: collidingRefreshID
        )
        let retiredSession = CoordinatedAuthSession(
            callbacks: AuthSessionRefreshCallbacks(
                currentAccessToken: { nil },
                isAccessTokenNearlyExpired: { true },
                loadRefreshedSession: { retiredResult },
                discardLoadedSession: { _ in },
                commitRefreshedSession: { _ in
                    guard let authorization = TokenRefreshCommitAuthorization.current else {
                        throw CancellationError()
                    }
                    await originatingCommitCount.increment()
                    if await replacementScope.session.beginAuthorizedRefreshCommit(authorization) {
                        await foreignAuthorizationAcceptedCount.increment()
                        await replacementScope.session.endAuthorizedRefreshCommit(authorization)
                    }
                },
                handleRefreshFailure: {}
            ),
            refreshCoordinator: TokenRefreshCoordinator(afterBeginningCommit: {
                await originatingCommitBegan.open()
                await releaseOriginatingCommit.wait()
            })
        )
        let originatingRefresh = Task {
            try await retiredSession.accessToken(policy: .forceRefresh)
        }

        await originatingCommitBegan.wait()
        retiredSession.close()
        await releaseOriginatingCommit.open()

        let originatingToken = try await originatingRefresh.value
        let originatingCallbackCount = await originatingCommitCount.value
        let foreignAcceptedCount = await foreignAuthorizationAcceptedCount.value
        XCTAssertEqual(originatingToken, .refreshed(retiredResult))
        XCTAssertEqual(originatingCallbackCount, 1)
        XCTAssertEqual(foreignAcceptedCount, 0)

        await replacementScope.session.discardLoadedSession(replacementResult)
        replacementCoordinator.close()
        await userCore.clearSession()
    }

    func testFailedCloseAuthorizedRefreshDoesNotRetainCompletedCommitID() async throws {
        let userCore = UserCore.shared
        await userCore.clearSession()
        await userCore.update(token: Token(
            token: "original",
            expiresAt: Date(timeIntervalSince1970: 4_102_444_800)
        ))
        let commitBegan = AsyncGate()
        let releaseCommit = AsyncGate()
        let refreshCoordinator = TokenRefreshCoordinator(
            afterBeginningCommit: {
                await commitBegan.open()
                await releaseCommit.wait()
            }
        )
        let coordinator = AppAuthSessionCoordinator(
            userCore: userCore,
            refreshCoordinator: refreshCoordinator
        ) {
            jwtDetail(token: "stale-refresh", expiresAtUnixSeconds: 4_102_444_800)
        }
        let refresh = Task {
            try await coordinator.accessToken(policy: .forceRefresh)
        }

        guard await XCTAssertGateOpens(commitBegan, "Timed out waiting for refresh commit authorization.") else {
            await releaseCommit.open()
            refresh.cancel()
            _ = await refresh.result
            await userCore.clearSession()
            return
        }
        coordinator.close()
        await userCore.update(token: Token(
            token: "replacement",
            expiresAt: Date(timeIntervalSince1970: 4_102_448_400)
        ))
        await releaseCommit.open()

        await XCTAssertThrowsErrorAsync({
            _ = try await refresh.value
        }) { _ in }
        XCTAssertEqual(try appAuthSessionCompletedAuthorizedCommitCount(for: coordinator), 0)
        let storedToken = await userCore.currentToken()?.token
        XCTAssertEqual(storedToken, "replacement")
        await userCore.clearSession()
    }

    func testCancelledCloseAuthorizedRefreshDoesNotRetainCompletedCommitID() async throws {
        let userCore = UserCore.shared
        await userCore.clearSession()
        await userCore.update(token: Token(
            token: "original",
            expiresAt: Date(timeIntervalSince1970: 4_102_444_800)
        ))
        let commitBegan = AsyncGate()
        let releaseCommit = AsyncGate()
        let refreshCoordinator = TokenRefreshCoordinator(
            afterBeginningCommit: {
                await commitBegan.open()
                await releaseCommit.wait()
            }
        )
        let coordinator = AppAuthSessionCoordinator(
            userCore: userCore,
            refreshCoordinator: refreshCoordinator
        ) {
            jwtDetail(token: "committed-refresh", expiresAtUnixSeconds: 4_102_444_800)
        }
        let refresh = Task {
            try await coordinator.accessToken(policy: .forceRefresh)
        }

        guard await XCTAssertGateOpens(commitBegan, "Timed out waiting for refresh commit authorization.") else {
            await releaseCommit.open()
            refresh.cancel()
            _ = await refresh.result
            await userCore.clearSession()
            return
        }
        coordinator.close()
        refresh.cancel()
        await releaseCommit.open()

        await XCTAssertThrowsErrorAsync({
            _ = try await refresh.value
        }) { error in
            XCTAssertTrue(error is CancellationError, "Expected CancellationError, got \(error)")
        }
        XCTAssertEqual(try appAuthSessionCompletedAuthorizedCommitCount(for: coordinator), 0)
        let storedToken = await userCore.currentToken()?.token
        XCTAssertEqual(storedToken, "committed-refresh")
        await userCore.clearSession()
    }

    func testCloseAuthorizedRefreshDoesNotReturnReplacementSessionToken() async throws {
        let userCore = UserCore.shared
        await userCore.clearSession()
        await userCore.update(token: Token(token: "original", expiresAt: Date(timeIntervalSince1970: 4_102_444_800)))
        let commitBegan = AsyncGate()
        let releaseCommit = AsyncGate()
        let revalidationStarted = AsyncGate()
        let releaseRevalidation = AsyncGate()
        let refreshCoordinator = TokenRefreshCoordinator(
            afterBeginningCommit: {
                await commitBegan.open()
                await releaseCommit.wait()
            }
        )
        let coordinator = AppAuthSessionCoordinator(
            userCore: userCore,
            beforeCurrentTokenContextSnapshotForTesting: {
                await revalidationStarted.open()
                await releaseRevalidation.wait()
            },
            refreshCoordinator: refreshCoordinator
        ) {
            jwtDetail(token: "closed-refresh", expiresAtUnixSeconds: 4_102_444_800)
        }
        let refresh = Task {
            try await coordinator.accessToken(policy: .forceRefresh)
        }

        guard await XCTAssertGateOpens(commitBegan, "Timed out waiting for refresh commit authorization.") else {
            await releaseCommit.open()
            await releaseRevalidation.open()
            refresh.cancel()
            _ = await refresh.result
            await userCore.clearSession()
            return
        }
        coordinator.close()
        await releaseCommit.open()
        guard await XCTAssertGateOpens(revalidationStarted, "Timed out waiting for close-authorized revalidation.") else {
            await releaseRevalidation.open()
            refresh.cancel()
            _ = await refresh.result
            await userCore.clearSession()
            return
        }

        await userCore.update(token: Token(token: "replacement", expiresAt: Date(timeIntervalSince1970: 4_102_448_400)))
        await releaseRevalidation.open()

        await XCTAssertThrowsErrorAsync({
            _ = try await refresh.value
        }) { error in
            XCTAssertTrue(error is CancellationError, "Expected CancellationError, got \(error)")
        }
        let storedToken = await userCore.currentToken()?.token
        XCTAssertEqual(storedToken, "replacement")
        XCTAssertEqual(try appAuthSessionCompletedAuthorizedCommitCount(for: coordinator), 0)
        await userCore.clearSession()
    }

    func testCloseAuthorizedRefreshCannotBindFailureGateToReplacementSession() async throws {
        let userCore = UserCore.shared
        await userCore.clearSession()
        await userCore.update(token: Token(
            token: "original",
            expiresAt: Date(timeIntervalSince1970: 4_102_444_800)
        ))
        let commitBegan = AsyncGate()
        let releaseCommit = AsyncGate()
        let tokenCommitted = AsyncGate()
        let releaseGateBinding = AsyncGate()
        let refreshCoordinator = TokenRefreshCoordinator(
            afterBeginningCommit: {
                await commitBegan.open()
                await releaseCommit.wait()
            }
        )
        let coordinator = AppAuthSessionCoordinator(
            userCore: userCore,
            afterRefreshSessionCommitUserCoreUpdateForTesting: {
                await tokenCommitted.open()
                await releaseGateBinding.wait()
            },
            refreshCoordinator: refreshCoordinator
        ) {
            jwtDetail(token: "closed-refresh", expiresAtUnixSeconds: 4_102_444_800)
        }
        let refresh = Task {
            try await coordinator.accessToken(policy: .forceRefresh)
        }

        guard await XCTAssertGateOpens(commitBegan, "Timed out waiting for refresh commit authorization.") else {
            await releaseCommit.open()
            await releaseGateBinding.open()
            refresh.cancel()
            _ = await refresh.result
            await userCore.clearSession()
            return
        }
        coordinator.close()
        await releaseCommit.open()
        guard await XCTAssertGateOpens(tokenCommitted, "Timed out waiting for committed refresh token.") else {
            await releaseGateBinding.open()
            refresh.cancel()
            _ = await refresh.result
            await userCore.clearSession()
            return
        }

        await userCore.update(token: Token(
            token: "replacement",
            expiresAt: Date(timeIntervalSince1970: 4_102_448_400)
        ))
        await releaseGateBinding.open()

        await XCTAssertThrowsErrorAsync({
            _ = try await refresh.value
        }) { error in
            XCTAssertTrue(error is CancellationError, "Expected CancellationError, got \(error)")
        }
        let storedToken = await userCore.currentToken()?.token
        XCTAssertEqual(storedToken, "replacement")
        await userCore.clearSession()
    }

    func testEpochRetiredAuthorizedRefreshCommitDoesNotRetainCompletedCommitID() async throws {
        let userCore = UserCore.shared
        await userCore.clearSession()
        await userCore.update(token: Token(token: "original", expiresAt: Date(timeIntervalSince1970: 4_102_444_800)))
        let commitBegan = AsyncGate()
        let releaseCommit = AsyncGate()
        let refreshCoordinator = TokenRefreshCoordinator(
            afterBeginningCommit: {
                await commitBegan.open()
                await releaseCommit.wait()
            }
        )
        let coordinator = AppAuthSessionCoordinator(
            userCore: userCore,
            refreshCoordinator: refreshCoordinator
        ) {
            jwtDetail(token: "retired-refresh", expiresAtUnixSeconds: 4_102_444_800)
        }
        let refresh = Task {
            try await coordinator.accessToken(policy: .forceRefresh)
        }

        guard await XCTAssertGateOpens(
            commitBegan,
            "Timed out waiting for refresh commit authorization."
        ) else {
            await releaseCommit.open()
            refresh.cancel()
            _ = await refresh.result
            await userCore.clearSession()
            return
        }

        _ = try await coordinator.beginAuthSessionCommit()
        await releaseCommit.open()

        await XCTAssertThrowsErrorAsync({
            _ = try await refresh.value
        }) { _ in }
        XCTAssertEqual(try appAuthSessionCompletedAuthorizedCommitCount(for: coordinator), 0)
        coordinator.close()
        await userCore.clearSession()
    }

    func testAppAuthSessionCoordinatorPlainCloseBeforeCommitAuthorizationDiscardsRefresh() async throws {
        let userCore = UserCore.shared
        await userCore.clearSession()
        await userCore.update(token: Token(token: "original", expiresAt: Date(timeIntervalSince1970: 4_102_444_800)))
        let beforeAuthorization = AsyncGate()
        let releaseAuthorization = AsyncGate()
        let authorizedCommits = ProtectedCounter()
        let refreshCoordinator = TokenRefreshCoordinator(
            beforeCommitAuthorizationRegistration: {
                await beforeAuthorization.open()
                await releaseAuthorization.wait()
            },
            afterBeginningCommit: {
                await authorizedCommits.increment()
            }
        )
        let coordinator = AppAuthSessionCoordinator(
            userCore: userCore,
            refreshCoordinator: refreshCoordinator
        ) {
            jwtDetail(token: "fresh", expiresAtUnixSeconds: 4_102_444_800)
        }
        let refresh = Task {
            try await coordinator.accessToken(policy: .forceRefresh)
        }

        guard await XCTAssertGateOpens(
            beforeAuthorization,
            "Timed out waiting for refresh to reach pre-authorization commit window."
        ) else {
            await releaseAuthorization.open()
            refresh.cancel()
            _ = await refresh.result
            await userCore.clearSession()
            return
        }
        coordinator.close()
        await releaseAuthorization.open()

        await XCTAssertThrowsErrorAsync({
            _ = try await refresh.value
        }) { error in
            XCTAssertTrue(error is CancellationError || error is TokenRefreshFlightError, "Unexpected error: \(error)")
        }
        let storedToken = await userCore.currentToken()
        let authorizedCommitCount = await authorizedCommits.value
        XCTAssertEqual("original", storedToken?.token)
        XCTAssertEqual(0, authorizedCommitCount)
        await userCore.clearSession()
    }

    func testAppAuthSessionCoordinatorDelaysRefreshLoadWhileRefreshFailureCleanupIsPending() async throws {
        let userCore = UserCore.shared
        await userCore.clearSession()
        await userCore.update(token: Token(token: "original", expiresAt: Date(timeIntervalSince1970: 4_102_444_800)))
        let failureCleanupStarted = AsyncGate()
        let releaseFailureCleanup = AsyncGate()
        let loaderCalls = ProtectedCounter()
        let coordinator = AppAuthSessionCoordinator(
            userCore: userCore,
            beforeRefreshFailureClearForTesting: {
                await failureCleanupStarted.open()
                await releaseFailureCleanup.wait()
            }
        ) {
            await loaderCalls.increment()
            return jwtDetail(token: "loaded-during-failure-cleanup", expiresAtUnixSeconds: 4_102_444_800)
        }
        let failure = Task {
            await coordinator.handleRefreshFailure()
        }

        do {
            await failureCleanupStarted.wait()
            let loaded = Task {
                try await coordinator.loadRefreshedSession()
            }
            await Task.yield()

            let callsWhileCleanupPending = await loaderCalls.value
            XCTAssertEqual(callsWhileCleanupPending, 0)

            await releaseFailureCleanup.open()
            await failure.value

            let result = try await loaded.value
            await XCTAssertThrowsErrorAsync({
                try await coordinator.commitRefreshedSession(result)
            }) { error in
                XCTAssertEqual(error as? AppAuthSessionCoordinatorError, .staleRefreshCommit)
            }
            let storedToken = await userCore.currentToken()
            XCTAssertNil(storedToken)
            await userCore.clearSession()
        } catch {
            await releaseFailureCleanup.open()
            failure.cancel()
            _ = await failure.result
            await userCore.clearSession()
            throw error
        }
    }

    func testAppAuthSessionCoordinatorCancelledRefreshLoadStopsWaitingForPendingCleanup() async throws {
        let userCore = UserCore.shared
        await userCore.clearSession()
        await userCore.update(token: Token(token: "original", expiresAt: Date(timeIntervalSince1970: 4_102_444_800)))
        let failureClearStarted = AsyncGate()
        let releaseFailureClear = AsyncGate()
        let refreshLoadWaitingForCleanup = AsyncGate()
        let coordinator = AppAuthSessionCoordinator(
            userCore: userCore,
            beforeRefreshFailureClearForTesting: {
                await failureClearStarted.open()
                await releaseFailureClear.wait()
            },
            beforePendingRefreshFailureWaitForTesting: {
                await refreshLoadWaitingForCleanup.open()
            }
        ) {
            jwtDetail(token: "loaded-during-failure-cleanup", expiresAtUnixSeconds: 4_102_444_800)
        }
        let failure = Task {
            await coordinator.handleRefreshFailure()
        }
        var loaded: Task<AuthSessionRefreshResult, Error>?

        do {
            await failureClearStarted.wait()
            loaded = Task {
                try await coordinator.loadRefreshedSession()
            }
            await refreshLoadWaitingForCleanup.wait()

            loaded?.cancel()
            let outcome = try await withThrowingTaskGroup(of: CancellationWaitOutcome.self) { group in
                group.addTask {
                    do {
                        _ = try await loaded?.value
                        return .completed
                    } catch is CancellationError {
                        return .cancelled
                    } catch {
                        return .otherError
                    }
                }
                group.addTask {
                    try await Task.sleep(nanoseconds: 100_000_000)
                    return .timedOut
                }
                let first = try await group.next() ?? .timedOut
                group.cancelAll()
                return first
            }

            XCTAssertEqual(outcome, .cancelled)
            await releaseFailureClear.open()
            await failure.value
            await userCore.clearSession()
        } catch {
            await releaseFailureClear.open()
            failure.cancel()
            loaded?.cancel()
            _ = await failure.result
            _ = await loaded?.result
            await userCore.clearSession()
            throw error
        }
    }

    func testAppAuthSessionCoordinatorKeepsRefreshLoadBlockedUntilAllRefreshFailureCleanupsFinish() async throws {
        let userCore = UserCore.shared
        await userCore.clearSession()
        await userCore.update(token: Token(token: "original", expiresAt: Date(timeIntervalSince1970: 4_102_444_800)))
        let firstCleanupStarted = AsyncGate()
        let secondCleanupStarted = AsyncGate()
        let releaseFirstCleanup = AsyncGate()
        let cleanupCalls = ProtectedCounter()
        let loaderCalls = ProtectedCounter()
        let coordinator = AppAuthSessionCoordinator(
            userCore: userCore,
            beforeRefreshFailureClearForTesting: {
                let attempt = await cleanupCalls.incrementAndValue()
                if attempt == 1 {
                    await firstCleanupStarted.open()
                    await releaseFirstCleanup.wait()
                } else if attempt == 2 {
                    await secondCleanupStarted.open()
                }
            }
        ) {
            await loaderCalls.increment()
            return jwtDetail(token: "loaded-between-cleanups", expiresAtUnixSeconds: 4_102_444_800)
        }
        let firstFailure = Task {
            await coordinator.handleRefreshFailure()
        }
        var secondFailure: Task<Void, Never>?

        do {
            await firstCleanupStarted.wait()
            secondFailure = Task {
                await coordinator.handleRefreshFailure()
            }
            await secondCleanupStarted.wait()
            let cleanupCallCount = await cleanupCalls.value
            XCTAssertEqual(cleanupCallCount, 2)

            let loaded = Task {
                try await coordinator.loadRefreshedSession()
            }
            await Task.yield()

            let loaderCallCountWhileFirstCleanupPending = await loaderCalls.value
            XCTAssertEqual(loaderCallCountWhileFirstCleanupPending, 0)

            await releaseFirstCleanup.open()
            await firstFailure.value
            await secondFailure?.value

            let result = try await loaded.value
            await XCTAssertThrowsErrorAsync({
                try await coordinator.commitRefreshedSession(result)
            }) { error in
                XCTAssertEqual(error as? AppAuthSessionCoordinatorError, .staleRefreshCommit)
            }
            let storedToken = await userCore.currentToken()
            XCTAssertNil(storedToken)
            await userCore.clearSession()
        } catch {
            await releaseFirstCleanup.open()
            firstFailure.cancel()
            secondFailure?.cancel()
            _ = await firstFailure.result
            _ = await secondFailure?.result
            await userCore.clearSession()
            throw error
        }
    }

    func testAppAuthSessionCoordinatorRefreshFailureClearDoesNotRemoveNewerTokenCommittedWhileCleanupIsPending() async throws {
        let userCore = UserCore.shared
        await userCore.clearSession()
        await userCore.update(token: Token(token: "original", expiresAt: Date(timeIntervalSince1970: 4_102_444_800)))
        let failureClearStarted = AsyncGate()
        let releaseFailureClear = AsyncGate()
        let coordinator = AppAuthSessionCoordinator(
            userCore: userCore,
            beforeRefreshFailureClearForTesting: {
                await failureClearStarted.open()
                await releaseFailureClear.wait()
            }
        ) {
            jwtDetail(token: "refresh", expiresAtUnixSeconds: 4_102_444_800)
        }
        let failure = Task {
            await coordinator.handleRefreshFailure()
        }

        do {
            await failureClearStarted.wait()
            await userCore.update(token: Token(token: "newer-token", expiresAt: Date(timeIntervalSince1970: 4_102_444_800)))
            await releaseFailureClear.open()
            await failure.value

            let storedToken = await userCore.currentToken()?.token
            let loginRequired = await userCore.loginRequired()
            XCTAssertEqual(storedToken, "newer-token")
            XCTAssertFalse(loginRequired)
            await userCore.clearSession()
        } catch {
            await releaseFailureClear.open()
            failure.cancel()
            _ = await failure.result
            await userCore.clearSession()
            throw error
        }
    }

    func testAppAuthSessionCoordinatorRefreshLoadWaitingBehindSkippedFailureClearCanCommitNewerSessionRefresh() async throws {
        let userCore = UserCore.shared
        await userCore.clearSession()
        await userCore.update(token: Token(token: "original", expiresAt: Date(timeIntervalSince1970: 4_102_444_800)))
        let failureClearStarted = AsyncGate()
        let releaseFailureClear = AsyncGate()
        let coordinator = AppAuthSessionCoordinator(
            userCore: userCore,
            beforeRefreshFailureClearForTesting: {
                await failureClearStarted.open()
                await releaseFailureClear.wait()
            }
        ) {
            jwtDetail(token: "refresh-after-new-login", expiresAtUnixSeconds: 4_102_444_800)
        }
        let failure = Task {
            await coordinator.handleRefreshFailure()
        }

        do {
            await failureClearStarted.wait()
            await userCore.update(token: Token(token: "newer-token", expiresAt: Date(timeIntervalSince1970: 4_102_444_800)))
            let loaded = Task {
                try await coordinator.loadRefreshedSession()
            }
            await Task.yield()

            await releaseFailureClear.open()
            await failure.value

            let result = try await loaded.value
            try await coordinator.commitRefreshedSession(result)
            let storedToken = await userCore.currentToken()?.token
            XCTAssertEqual(storedToken, "refresh-after-new-login")
            await userCore.clearSession()
        } catch {
            await releaseFailureClear.open()
            failure.cancel()
            _ = await failure.result
            await userCore.clearSession()
            throw error
        }
    }

    func testAppAuthSessionCoordinatorRefreshFailureGateDoesNotClearLoginAfterLoaderObservedOldGeneration() async throws {
        let userCore = UserCore.shared
        await userCore.clearSession()
        await userCore.update(token: Token(token: "original", expiresAt: Date(timeIntervalSince1970: 4_102_444_800)))
        let loaderStarted = AsyncGate()
        let releaseLoader = AsyncGate()
        let coordinator = AppAuthSessionCoordinator(userCore: userCore) {
            await loaderStarted.open()
            await releaseLoader.wait()
            throw NetworkError.unauthorized(nil, data: Data())
        }
        let refresh = Task {
            try await coordinator.accessToken(policy: .forceRefresh)
        }

        do {
            await loaderStarted.wait()
            await userCore.update(token: Token(token: "newer-token", expiresAt: Date(timeIntervalSince1970: 4_102_444_800)))
            await releaseLoader.open()

            do {
                _ = try await refresh.value
                XCTFail("Expected refresh flight failure")
            } catch let error as TokenRefreshFlightError {
                XCTAssertTrue(error.failureReportGate.markReportedIfNeeded())
                await coordinator.handleRefreshFailure(failureReportGate: error.failureReportGate)
            } catch {
                XCTFail("Expected TokenRefreshFlightError, got \(error)")
            }

            let storedToken = await userCore.currentToken()?.token
            XCTAssertEqual(storedToken, "newer-token")
            await userCore.clearSession()
        } catch {
            await releaseLoader.open()
            refresh.cancel()
            _ = try? await refresh.value
            await userCore.clearSession()
            throw error
        }
    }

    func testAppAuthSessionCoordinatorOverlappingRefreshFailureClearHonorsLaterBoundGeneration() async throws {
        let userCore = UserCore.shared
        await userCore.clearSession()
        await userCore.update(token: Token(token: "original", expiresAt: Date(timeIntervalSince1970: 4_102_444_800)))
        let firstClearStarted = AsyncGate()
        let secondClearStarted = AsyncGate()
        let releaseFirstClear = AsyncGate()
        let clearCalls = ProtectedCounter()
        let coordinator = AppAuthSessionCoordinator(
            userCore: userCore,
            beforeRefreshFailureClearForTesting: {
                let attempt = await clearCalls.incrementAndValue()
                if attempt == 1 {
                    await firstClearStarted.open()
                    await releaseFirstClear.wait()
                } else if attempt == 2 {
                    await secondClearStarted.open()
                }
            }
        ) {
            jwtDetail(token: "refresh", expiresAtUnixSeconds: 4_102_444_800)
        }
        let firstFailure = Task {
            await coordinator.handleRefreshFailure()
        }
        var secondFailure: Task<Void, Never>?

        do {
            await firstClearStarted.wait()
            await userCore.update(token: Token(token: "newer-token", expiresAt: Date(timeIntervalSince1970: 4_102_444_800)))
            let gate = TokenRefreshFailureReportGate()
            gate.bindSessionGenerationIfUnset(await userCore.sessionGeneration())
            XCTAssertTrue(gate.markReportedIfNeeded())

            secondFailure = Task {
                await coordinator.handleRefreshFailure(failureReportGate: gate)
            }
            await secondClearStarted.wait()
            await releaseFirstClear.open()
            await firstFailure.value
            await secondFailure?.value

            let storedToken = await userCore.currentToken()
            XCTAssertNil(storedToken)
            await userCore.clearSession()
        } catch {
            await releaseFirstClear.open()
            firstFailure.cancel()
            secondFailure?.cancel()
            _ = await firstFailure.result
            _ = await secondFailure?.result
            await userCore.clearSession()
            throw error
        }
    }

    func testAppAuthSessionCoordinatorOverlappingPublicRefreshFailureClearsCurrentGeneration() async throws {
        let userCore = UserCore.shared
        await userCore.clearSession()
        await userCore.update(token: Token(token: "original", expiresAt: Date(timeIntervalSince1970: 4_102_444_800)))
        let firstClearStarted = AsyncGate()
        let secondClearStarted = AsyncGate()
        let releaseFirstClear = AsyncGate()
        let clearCalls = ProtectedCounter()
        let coordinator = AppAuthSessionCoordinator(
            userCore: userCore,
            beforeRefreshFailureClearForTesting: {
                let attempt = await clearCalls.incrementAndValue()
                if attempt == 1 {
                    await firstClearStarted.open()
                    await releaseFirstClear.wait()
                } else if attempt == 2 {
                    await secondClearStarted.open()
                }
            }
        ) {
            jwtDetail(token: "refresh", expiresAtUnixSeconds: 4_102_444_800)
        }
        let firstFailure = Task {
            await coordinator.handleRefreshFailure()
        }
        var secondFailure: Task<Void, Never>?

        do {
            await firstClearStarted.wait()
            await userCore.update(token: Token(token: "newer-token", expiresAt: Date(timeIntervalSince1970: 4_102_444_800)))

            secondFailure = Task {
                await coordinator.handleRefreshFailure()
            }
            await secondClearStarted.wait()
            await releaseFirstClear.open()
            await firstFailure.value
            await secondFailure?.value

            let storedToken = await userCore.currentToken()
            let loginRequired = await userCore.loginRequired()
            XCTAssertNil(storedToken)
            XCTAssertTrue(loginRequired)
            await userCore.clearSession()
        } catch {
            await releaseFirstClear.open()
            firstFailure.cancel()
            secondFailure?.cancel()
            _ = await firstFailure.result
            _ = await secondFailure?.result
            await userCore.clearSession()
            throw error
        }
    }

    func testAppAuthSessionCoordinatorOverlappingPublicRefreshFailureDoesNotLoseInvalidationDuringGenerationCapture() async throws {
        let userCore = UserCore.shared
        await userCore.clearSession()
        await userCore.update(token: Token(token: "original", expiresAt: Date(timeIntervalSince1970: 4_102_444_800)))
        let firstClearStarted = AsyncGate()
        let releaseFirstClear = AsyncGate()
        let secondGenerationCaptureStarted = AsyncGate()
        let releaseSecondGenerationCapture = AsyncGate()
        let clearCalls = ProtectedCounter()
        let coordinator = AppAuthSessionCoordinator(
            userCore: userCore,
            beforeRefreshFailureClearForTesting: {
                await clearCalls.increment()
                if await clearCalls.value == 1 {
                    await firstClearStarted.open()
                    await releaseFirstClear.wait()
                }
            },
            beforeExistingPendingRefreshFailureGenerationCaptureForTesting: {
                await secondGenerationCaptureStarted.open()
                await releaseSecondGenerationCapture.wait()
            }
        ) {
            jwtDetail(token: "refresh", expiresAtUnixSeconds: 4_102_444_800)
        }
        let firstFailure = Task {
            await coordinator.handleRefreshFailure()
        }

        do {
            await firstClearStarted.wait()
            await userCore.update(token: Token(token: "newer-token", expiresAt: Date(timeIntervalSince1970: 4_102_444_800)))
            let secondFailure = Task {
                await coordinator.handleRefreshFailure()
            }
            await secondGenerationCaptureStarted.wait()

            await releaseFirstClear.open()
            await releaseSecondGenerationCapture.open()
            await firstFailure.value
            await secondFailure.value

            let storedToken = await userCore.currentToken()
            let loginRequired = await userCore.loginRequired()
            XCTAssertNil(storedToken)
            XCTAssertTrue(loginRequired)
            await userCore.clearSession()
        } catch {
            await releaseFirstClear.open()
            await releaseSecondGenerationCapture.open()
            firstFailure.cancel()
            _ = await firstFailure.result
            await userCore.clearSession()
            throw error
        }
    }

    func testStaleFailureGateCannotJoinOverlappingPendingCleanup() async throws {
        let userCore = UserCore.shared
        await userCore.clearSession()
        await userCore.update(token: Token(token: "original", expiresAt: Date(timeIntervalSince1970: 4_102_444_800)))
        let firstClearStarted = AsyncGate()
        let releaseFirstClear = AsyncGate()
        let staleGateValidationStarted = AsyncGate()
        let releaseStaleGateValidation = AsyncGate()
        let clearCalls = ProtectedCounter()
        let coordinator = AppAuthSessionCoordinator(
            userCore: userCore,
            beforeRefreshFailureClearForTesting: {
                await clearCalls.increment()
                if await clearCalls.value == 1 {
                    await firstClearStarted.open()
                    await releaseFirstClear.wait()
                }
            },
            beforeExistingPendingRefreshFailureGenerationCaptureForTesting: {
                await staleGateValidationStarted.open()
                await releaseStaleGateValidation.wait()
            }
        ) {
            jwtDetail(token: "unused-refresh", expiresAtUnixSeconds: 4_102_444_800)
        }
        let initialLease = try coordinator.acquireNetworkRequestEpochLease()
        let initialEpoch = initialLease.epoch.rawValue
        initialLease.finish()
        let firstFailure = Task {
            await coordinator.handleRefreshFailure()
        }

        guard await XCTAssertGateOpens(
            firstClearStarted,
            "First refresh failure should leave a pending cleanup before the stale failure arrives"
        ) else {
            await releaseFirstClear.open()
            firstFailure.cancel()
            _ = await firstFailure.result
            await userCore.clearSession()
            return
        }

        let staleGate = TokenRefreshFailureReportGate()
        staleGate.bindSessionIfUnset(
            epoch: initialEpoch + 1,
            generation: await userCore.sessionGeneration() + 1
        )
        XCTAssertTrue(staleGate.markReportedIfNeeded())
        let staleFailure = Task {
            await coordinator.handleRefreshFailure(failureReportGate: staleGate)
        }

        guard await XCTAssertGateOpens(
            staleGateValidationStarted,
            "Stale failure should pause before validating its epoch-generation gate"
        ) else {
            await releaseFirstClear.open()
            await releaseStaleGateValidation.open()
            firstFailure.cancel()
            staleFailure.cancel()
            _ = await firstFailure.result
            _ = await staleFailure.result
            await userCore.clearSession()
            return
        }

        let stateBeforeRejection = try appAuthSessionCoordinatorRefreshFailureState(for: coordinator)
        XCTAssertEqual(stateBeforeRejection.refreshGeneration, 1)
        XCTAssertEqual(stateBeforeRejection.activeParticipantCount, 1)
        XCTAssertEqual(stateBeforeRejection.stagedSessionCount, 0)

        await releaseFirstClear.open()
        await firstFailure.value
        await releaseStaleGateValidation.open()
        await staleFailure.value

        let finalState = try appAuthSessionCoordinatorRefreshFailureState(for: coordinator)
        XCTAssertEqual(finalState.refreshGeneration, 1)
        XCTAssertEqual(finalState.activeParticipantCount, 0)
        XCTAssertEqual(finalState.stagedSessionCount, 0)
        let currentToken = await userCore.currentToken()
        let loginRequired = await userCore.loginRequired()
        XCTAssertNil(currentToken)
        XCTAssertTrue(loginRequired)
        await userCore.clearSession()
    }

    func testValidFailureGateRetriesAfterStaleTransitionOwnerExitsWithoutPendingCleanup() async throws {
        let userCore = UserCore.shared
        await userCore.clearSession()
        await userCore.update(token: Token(token: "current", expiresAt: Date(timeIntervalSince1970: 4_102_444_800)))
        let sessionGeneration = await userCore.sessionGeneration()
        let staleSnapshotStarted = AsyncGate()
        let releaseStaleSnapshot = AsyncGate()
        let validContenderReachedArbitration = AsyncGate()
        let clearCalls = ProtectedCounter()
        let coordinator = AppAuthSessionCoordinator(
            userCore: userCore,
            beforeRefreshFailureClearForTesting: {
                await clearCalls.increment()
            },
            beforeNewRefreshFailureGenerationCaptureForTesting: {
                await staleSnapshotStarted.open()
                await releaseStaleSnapshot.wait()
            },
            beforeRefreshFailureTransitionRetryForTesting: {
                await validContenderReachedArbitration.open()
            }
        ) {
            jwtDetail(token: "unused-refresh", expiresAtUnixSeconds: 4_102_444_800)
        }
        let currentLease = try coordinator.acquireNetworkRequestEpochLease()
        let currentEpoch = currentLease.epoch.rawValue
        currentLease.finish()
        let staleGate = TokenRefreshFailureReportGate()
        staleGate.bindSessionIfUnset(epoch: currentEpoch + 1, generation: sessionGeneration)
        let validGate = TokenRefreshFailureReportGate()
        validGate.bindSessionIfUnset(epoch: currentEpoch, generation: sessionGeneration)
        XCTAssertTrue(staleGate.markReportedIfNeeded())
        XCTAssertTrue(validGate.markReportedIfNeeded())
        let staleFailure = Task {
            await coordinator.handleRefreshFailure(failureReportGate: staleGate)
        }

        guard await XCTAssertGateOpens(
            staleSnapshotStarted,
            "Stale failure should own the transition before snapshot and pending-clear registration"
        ) else {
            await releaseStaleSnapshot.open()
            staleFailure.cancel()
            _ = await staleFailure.result
            await userCore.clearSession()
            return
        }

        let validFailure = Task {
            await coordinator.handleRefreshFailure(failureReportGate: validGate)
        }
        guard await XCTAssertGateOpens(
            validContenderReachedArbitration,
            "Valid failure should contend while the stale transition owner has no pending clear"
        ) else {
            await releaseStaleSnapshot.open()
            staleFailure.cancel()
            validFailure.cancel()
            _ = await staleFailure.result
            _ = await validFailure.result
            await userCore.clearSession()
            return
        }

        await releaseStaleSnapshot.open()
        await staleFailure.value
        await validFailure.value

        let currentToken = await userCore.currentToken()
        let loginRequired = await userCore.loginRequired()
        let finalSessionGeneration = await userCore.sessionGeneration()
        let clearCallCount = await clearCalls.value
        XCTAssertNil(currentToken)
        XCTAssertTrue(loginRequired)
        XCTAssertEqual(finalSessionGeneration, sessionGeneration + 1)
        XCTAssertEqual(clearCallCount, 1)
        await userCore.clearSession()
    }

    func testAppAuthSessionCoordinatorOverlappingRefreshFailureClearReportsAnySuccessfulClearToWaiters() async throws {
        let userCore = UserCore.shared
        await userCore.clearSession()
        await userCore.update(token: Token(token: "original", expiresAt: Date(timeIntervalSince1970: 4_102_444_800)))
        let firstClearStarted = AsyncGate()
        let releaseFirstClear = AsyncGate()
        let secondClearStarted = AsyncGate()
        let releaseSecondClear = AsyncGate()
        let firstClearFinished = AsyncGate()
        let clearCalls = ProtectedCounter()
        let finishedClearCalls = ProtectedCounter()
        let loaderCalls = ProtectedCounter()
        let coordinator = AppAuthSessionCoordinator(
            userCore: userCore,
            beforeRefreshFailureClearForTesting: {
                let attempt = await clearCalls.incrementAndValue()
                if attempt == 1 {
                    await firstClearStarted.open()
                    await releaseFirstClear.wait()
                } else {
                    await secondClearStarted.open()
                    await releaseSecondClear.wait()
                }
            },
            afterRefreshFailureClearForTesting: {
                if await finishedClearCalls.incrementAndValue() == 1 {
                    await firstClearFinished.open()
                }
            }
        ) {
            await loaderCalls.increment()
            return jwtDetail(token: "refresh-after-overlap", expiresAtUnixSeconds: 4_102_444_800)
        }
        let firstFailure = Task {
            await coordinator.handleRefreshFailure()
        }
        var secondFailure: Task<Void, Never>?

        do {
            await firstClearStarted.wait()
            secondFailure = Task {
                await coordinator.handleRefreshFailure()
            }
            await secondClearStarted.wait()
            let loaded = Task {
                try await coordinator.loadRefreshedSession()
            }
            await Task.yield()
            let loaderCallCountWhileCleanupPending = await loaderCalls.value
            XCTAssertEqual(loaderCallCountWhileCleanupPending, 0)

            await releaseFirstClear.open()
            await firstClearFinished.wait()
            await userCore.update(token: Token(token: "newer-token", expiresAt: Date(timeIntervalSince1970: 4_102_444_800)))
            await releaseSecondClear.open()
            await firstFailure.value
            await secondFailure?.value

            let result = try await loaded.value
            await XCTAssertThrowsErrorAsync({
                try await coordinator.commitRefreshedSession(result)
            }) { error in
                XCTAssertEqual(error as? AppAuthSessionCoordinatorError, .staleRefreshCommit)
            }
            await userCore.clearSession()
        } catch {
            await releaseFirstClear.open()
            await releaseSecondClear.open()
            firstFailure.cancel()
            secondFailure?.cancel()
            _ = await firstFailure.result
            _ = await secondFailure?.result
            await userCore.clearSession()
            throw error
        }
    }

    func testAppAuthSessionCoordinatorReuseRefreshFailureKeepsCurrentToken() async throws {
        let userCore = UserCore.shared
        await userCore.update(token: Token(
            token: "stale-token",
            expiresAt: Date().addingTimeInterval(-3600)
        ))
        let coordinator = AppAuthSessionCoordinator {
            throw NetworkError.requestFailed(NetworkWiringTestError.expectedJSONObject)
        }

        do {
            let refreshError = await thrownErrorAsync("Expected reuse refresh failure") {
                _ = try await coordinator.accessToken(policy: .reuseIfValid)
            }
            XCTAssertNotNil(refreshError)

            let currentToken = await userCore.currentToken()?.token
            XCTAssertEqual(currentToken, "stale-token")
            await userCore.clearSession()
        } catch {
            await userCore.clearSession()
            throw error
        }
    }

    func testAppAuthSessionCoordinatorRefreshFailureClearsStagedRefreshSessions() async throws {
        let userCore = UserCore.shared
        await userCore.clearSession()
        let token = jwtDetail(token: "staged-token", expiresAtUnixSeconds: 4_102_444_800)
        let coordinator = AppAuthSessionCoordinator(userCore: userCore) {
            token
        }

        do {
            let result = try await coordinator.loadRefreshedSession()

            await coordinator.handleRefreshFailure()

            await XCTAssertThrowsErrorAsync({
                try await coordinator.commitRefreshedSession(result)
            }) { error in
                XCTAssertEqual(error as? AppAuthSessionCoordinatorError, .staleRefreshCommit)
            }
            await userCore.clearSession()
        } catch {
            await userCore.clearSession()
            throw error
        }
    }

    func testAppAuthSessionCoordinatorRefreshFailureCanClearSessionAndReturnToLogin() async throws {
        let userCore = UserCore.shared
        await userCore.update(token: Token(
            token: "expired-token",
            expiresAt: Date().addingTimeInterval(-3600)
        ))
        let coordinator = AppAuthSessionCoordinator {
            throw NetworkError.unauthorized(nil, data: Data())
        }

        do {
            let refreshError = await thrownErrorAsync("Expected refresh failure") {
                _ = try await coordinator.accessToken(policy: .forceRefresh)
            }
            XCTAssertNotNil(refreshError)

            let tokenBeforeFailureHandling = await userCore.currentToken()?.token
            XCTAssertEqual(tokenBeforeFailureHandling, "expired-token")

            await coordinator.handleRefreshFailure()
            let currentToken = await userCore.currentToken()
            XCTAssertNil(currentToken)
            await userCore.clearSession()
        } catch {
            await userCore.clearSession()
            throw error
        }
    }

    func testAppAuthSessionCoordinatorTerminalFailurePublishesLoginRequiredAndReplacementLoginClearsIt() async throws {
        let userCore = UserCore()
        await userCore.clearSession()
        await userCore.update(token: Token(token: "expired-token", expiresAt: Date().addingTimeInterval(-3600)))
        let coordinator = AppAuthSessionCoordinator(userCore: userCore) {
            throw NetworkError.unauthorized(nil, data: Data())
        }

        do {
            await coordinator.handleRefreshFailure()

            let terminalSnapshot = await userCore.currentTokenSnapshot()
            XCTAssertNil(terminalSnapshot.token)
            XCTAssertTrue(terminalSnapshot.loginRequired)

            let loginGeneration = try await coordinator.beginAuthSessionCommit()
            let didCommit = await coordinator.commitAuthSession(
                jwtDetail(token: "replacement-login-token", expiresAtUnixSeconds: 4_102_444_800),
                expectedSessionGeneration: loginGeneration
            )
            let replacementSnapshot = await userCore.currentTokenSnapshot()
            XCTAssertTrue(didCommit)
            XCTAssertEqual(replacementSnapshot.token?.token, "replacement-login-token")
            XCTAssertFalse(replacementSnapshot.loginRequired)
            await userCore.clearSession()
        } catch {
            await userCore.clearSession()
            throw error
        }
    }

    func testCurrentTerminalInvalidationRetiresLeaseAndOpensNextEpoch() async throws {
        let userCore = UserCore.shared
        await userCore.clearSession()
        await userCore.update(token: Token(token: "expired-token", expiresAt: Date().addingTimeInterval(-3600)))
        let generation = await userCore.sessionGeneration()
        let coordinator = AppAuthSessionCoordinator(userCore: userCore) {
            throw NetworkError.unauthorized(nil, data: Data())
        }
        let oldLease = try coordinator.acquireNetworkRequestEpochLease()
        let failureGate = TokenRefreshFailureReportGate()
        failureGate.bindSessionIfUnset(epoch: oldLease.epoch.rawValue, generation: generation)
        XCTAssertTrue(failureGate.markReportedIfNeeded())

        await coordinator.handleRefreshFailure(failureReportGate: failureGate)

        XCTAssertThrowsError(try oldLease.checkActive()) { error in
            XCTAssertTrue(error is CancellationError, "Expected CancellationError, got \(error)")
        }
        let nextLease = try coordinator.acquireNetworkRequestEpochLease()
        defer { nextLease.finish() }
        let currentToken = await userCore.currentToken()
        let loginRequired = await userCore.loginRequired()
        XCTAssertEqual(nextLease.epoch.rawValue, 1)
        XCTAssertNil(currentToken)
        XCTAssertTrue(loginRequired)
        await userCore.clearSession()
    }

    func testTerminalInvalidationShieldsCleanupButCallerRemainsCancelled() async throws {
        let userCore = UserCore.shared
        await userCore.clearSession()
        await userCore.update(token: Token(token: "expired-token"))
        let generation = await userCore.sessionGeneration()
        let cleanupCancellationObservations = ProtectedCounter()
        let coordinator = AppAuthSessionCoordinator(
            userCore: userCore,
            beforeRefreshFailureClearForTesting: {
                if Task.isCancelled {
                    await cleanupCancellationObservations.increment()
                }
            }
        ) {
            throw NetworkError.unauthorized(nil, data: Data())
        }
        let lease = try coordinator.acquireNetworkRequestEpochLease()
        let failureGate = TokenRefreshFailureReportGate()
        failureGate.bindSessionIfUnset(epoch: lease.epoch.rawValue, generation: generation)
        XCTAssertTrue(failureGate.markReportedIfNeeded())
        let start = AsyncGate()
        let request = Task {
            await start.wait()
            await coordinator.handleRefreshFailure(failureReportGate: failureGate)
            try Task.checkCancellation()
        }
        lease.installCancellation {
            request.cancel()
        }

        await start.open()
        await XCTAssertThrowsErrorAsync({
            try await request.value
        }) { error in
            XCTAssertTrue(error is CancellationError, "Expected CancellationError, got \(error)")
        }

        let currentToken = await userCore.currentToken()
        let loginRequired = await userCore.loginRequired()
        let cleanupSawCancellation = await cleanupCancellationObservations.value
        XCTAssertNil(currentToken)
        XCTAssertTrue(loginRequired)
        XCTAssertEqual(cleanupSawCancellation, 0)
        await userCore.clearSession()
    }

    func testRetiredRefreshScopeFailureCleanupCannotInvalidateNewLogin() async throws {
        let userCore = UserCore()
        await userCore.clearSession()
        await userCore.update(token: Token(token: "account-a-token"))
        let coordinator = AppAuthSessionCoordinator(userCore: userCore) {
            throw NetworkError.unauthorized(nil, data: Data())
        }
        let retiredScope = try appAuthSessionRefreshFlightObserver(for: coordinator)

        let loginGeneration = try await coordinator.beginAuthSessionCommit()
        let didCommit = await coordinator.commitAuthSession(
            jwtDetail(token: "account-b-token", expiresAtUnixSeconds: 4_102_444_800),
            expectedSessionGeneration: loginGeneration
        )
        XCTAssertTrue(didCommit)

        await retiredScope.session.handleRefreshFailure()

        let storedToken = await userCore.currentToken()?.token
        let loginRequired = await userCore.loginRequired()
        let currentLease = try coordinator.acquireNetworkRequestEpochLease()
        defer { currentLease.finish() }
        XCTAssertEqual(storedToken, "account-b-token")
        XCTAssertFalse(loginRequired)
        XCTAssertEqual(currentLease.epoch.rawValue, 1)
        await userCore.clearSession()
    }

    func testTerminalInvalidationRejectsWrongEpochWithCurrentGeneration() async throws {
        let userCore = UserCore.shared
        await userCore.clearSession()
        await userCore.update(token: Token(token: "current-token"))
        let generation = await userCore.sessionGeneration()
        let coordinator = AppAuthSessionCoordinator(userCore: userCore) {
            throw NetworkError.unauthorized(nil, data: Data())
        }
        let currentLease = try coordinator.acquireNetworkRequestEpochLease()
        defer { currentLease.finish() }
        let staleGate = TokenRefreshFailureReportGate()
        staleGate.bindSessionIfUnset(
            epoch: currentLease.epoch.rawValue + 1,
            generation: generation
        )
        XCTAssertTrue(staleGate.markReportedIfNeeded())

        await coordinator.handleRefreshFailure(failureReportGate: staleGate)

        XCTAssertNoThrow(try currentLease.checkActive())
        let storedToken = await userCore.currentToken()?.token
        let loginRequired = await userCore.loginRequired()
        XCTAssertEqual(storedToken, "current-token")
        XCTAssertFalse(loginRequired)
        await userCore.clearSession()
    }

    func testSameEpochStaleScopeCleanupCannotInvalidateNewerRefreshGeneration() async throws {
        let userCore = UserCore.shared
        await userCore.clearSession()
        await userCore.update(token: Token(token: "account-token"))
        let coordinator = AppAuthSessionCoordinator(userCore: userCore) {
            jwtDetail(token: "newer-refresh-token", expiresAtUnixSeconds: 4_102_444_800)
        }
        let scope = try appAuthSessionRefreshFlightObserver(for: coordinator)
        let requestLease = try coordinator.acquireNetworkRequestEpochLease()
        defer { requestLease.finish() }
        let refreshed = try await scope.session.loadRefreshedSession()
        try await scope.session.commitRefreshedSession(refreshed)

        await scope.session.handleRefreshFailure()

        XCTAssertNoThrow(try requestLease.checkActive())
        let storedToken = await userCore.currentToken()?.token
        let loginRequired = await userCore.loginRequired()
        XCTAssertEqual(storedToken, "newer-refresh-token")
        XCTAssertFalse(loginRequired)
        await userCore.clearSession()
    }

    func testAppAuthSessionCoordinatorRepeatedTerminalRefreshFailureKeepsLoginRequiredGenerationStable() async throws {
        let userCore = UserCore.shared
        await userCore.clearSession()
        await userCore.update(token: Token(token: "expired-token", expiresAt: Date().addingTimeInterval(-3600)))
        let coordinator = AppAuthSessionCoordinator(userCore: userCore) {
            throw NetworkError.unauthorized(nil, data: Data())
        }

        do {
            await coordinator.handleRefreshFailure()
            let generationAfterFirstFailure = await userCore.sessionGeneration()
            await coordinator.handleRefreshFailure()

            let currentToken = await userCore.currentToken()
            let loginRequired = await userCore.loginRequired()
            let generationAfterSecondFailure = await userCore.sessionGeneration()
            XCTAssertNil(currentToken)
            XCTAssertTrue(loginRequired)
            XCTAssertEqual(generationAfterSecondFailure, generationAfterFirstFailure)
            await userCore.clearSession()
        } catch {
            await userCore.clearSession()
            throw error
        }
    }

    func testAppAuthSessionCoordinatorCloseThenRefreshFailurePreservesCurrentSessionState() async throws {
        let userCore = UserCore.shared
        await userCore.clearSession()
        await userCore.update(token: Token(token: "current-token", expiresAt: Date(timeIntervalSince1970: 4_102_444_800)))
        let coordinator = AppAuthSessionCoordinator(userCore: userCore) {
            throw NetworkError.unauthorized(nil, data: Data())
        }

        coordinator.close()
        await coordinator.handleRefreshFailure()

        let storedToken = await userCore.currentToken()?.token
        let loginRequired = await userCore.loginRequired()
        XCTAssertEqual(storedToken, "current-token")
        XCTAssertFalse(loginRequired)
        await userCore.clearSession()
    }

    func testAdmittedTerminalInvalidationClearsSameGenerationAfterCoordinatorClose() async throws {
        let userCore = UserCore.shared
        await userCore.clearSession()
        await userCore.update(token: Token(token: "expired-token"))
        let generation = await userCore.sessionGeneration()
        let clearAdmitted = AsyncGate()
        let releaseClear = AsyncGate()
        let coordinator = AppAuthSessionCoordinator(
            userCore: userCore,
            beforeRefreshFailureClearForTesting: {
                await clearAdmitted.open()
                await releaseClear.wait()
            }
        ) {
            throw NetworkError.unauthorized(nil, data: Data())
        }
        let lease = try coordinator.acquireNetworkRequestEpochLease()
        let failureGate = TokenRefreshFailureReportGate()
        failureGate.bindSessionIfUnset(epoch: lease.epoch.rawValue, generation: generation)
        XCTAssertTrue(failureGate.markReportedIfNeeded())
        let failure = Task {
            await coordinator.handleRefreshFailure(failureReportGate: failureGate)
        }

        guard await XCTAssertGateOpens(
            clearAdmitted,
            "Terminal invalidation should be admitted before coordinator close"
        ) else {
            await releaseClear.open()
            failure.cancel()
            _ = await failure.result
            await userCore.clearSession()
            return
        }
        coordinator.close()
        await releaseClear.open()
        await failure.value

        let snapshot = await userCore.currentTokenSnapshot()
        XCTAssertNil(snapshot.token)
        XCTAssertTrue(snapshot.loginRequired)
        await userCore.clearSession()
    }

    func testBoundButUnclaimedFailureGateCannotGainDurableAuthorityAcrossClose() async throws {
        let userCore = UserCore.shared
        await userCore.clearSession()
        await userCore.update(token: Token(token: "current-token"))
        let generation = await userCore.sessionGeneration()
        let clearAdmitted = AsyncGate()
        let releaseClear = AsyncGate()
        let coordinator = AppAuthSessionCoordinator(
            userCore: userCore,
            beforeRefreshFailureClearForTesting: {
                await clearAdmitted.open()
                await releaseClear.wait()
            }
        ) {
            throw NetworkError.unauthorized(nil, data: Data())
        }
        let lease = try coordinator.acquireNetworkRequestEpochLease()
        let failureGate = TokenRefreshFailureReportGate()
        failureGate.bindSessionIfUnset(epoch: lease.epoch.rawValue, generation: generation)
        let leaseCancelled = DispatchSemaphore(value: 0)
        lease.installCancellation {
            leaseCancelled.signal()
        }
        let failure = Task {
            await coordinator.handleRefreshFailure(failureReportGate: failureGate)
        }

        let reachedClear = await clearAdmitted.wait(timeoutNanoseconds: 200_000_000)
        XCTAssertEqual(leaseCancelled.wait(timeout: .now() + 0.05), .timedOut)
        XCTAssertNoThrow(try lease.checkActive())
        coordinator.close()
        await releaseClear.open()
        await failure.value

        XCTAssertFalse(reachedClear, "A bound-only gate must not enter terminal cleanup")
        let snapshot = await userCore.currentTokenSnapshot()
        XCTAssertEqual(snapshot.token?.token, "current-token")
        XCTAssertFalse(snapshot.loginRequired)
        XCTAssertTrue(failureGate.isBoundToSession(epoch: lease.epoch.rawValue, generation: generation))
        await userCore.clearSession()
    }

    func testAdmittedTerminalInvalidationAfterCloseCannotClearReplacementGeneration() async throws {
        let userCore = UserCore.shared
        await userCore.clearSession()
        await userCore.update(token: Token(token: "expired-token"))
        let generation = await userCore.sessionGeneration()
        let clearAdmitted = AsyncGate()
        let releaseClear = AsyncGate()
        let coordinator = AppAuthSessionCoordinator(
            userCore: userCore,
            beforeRefreshFailureClearForTesting: {
                await clearAdmitted.open()
                await releaseClear.wait()
            }
        ) {
            throw NetworkError.unauthorized(nil, data: Data())
        }
        let lease = try coordinator.acquireNetworkRequestEpochLease()
        let failureGate = TokenRefreshFailureReportGate()
        failureGate.bindSessionIfUnset(epoch: lease.epoch.rawValue, generation: generation)
        XCTAssertTrue(failureGate.markReportedIfNeeded())
        let failure = Task {
            await coordinator.handleRefreshFailure(failureReportGate: failureGate)
        }

        guard await XCTAssertGateOpens(
            clearAdmitted,
            "Terminal invalidation should be admitted before replacing the session"
        ) else {
            await releaseClear.open()
            failure.cancel()
            _ = await failure.result
            await userCore.clearSession()
            return
        }
        coordinator.close()
        await userCore.update(token: Token(token: "replacement-token"))
        await releaseClear.open()
        await failure.value

        let snapshot = await userCore.currentTokenSnapshot()
        XCTAssertEqual(snapshot.token?.token, "replacement-token")
        XCTAssertFalse(snapshot.loginRequired)
        await userCore.clearSession()
    }

    func testAdmittedNonTerminalCleanupCannotWriteAfterCoordinatorClose() async throws {
        let userCore = UserCore.shared
        await userCore.clearSession()
        await userCore.update(token: Token(token: "current-token"))
        let clearAdmitted = AsyncGate()
        let releaseClear = AsyncGate()
        let coordinator = AppAuthSessionCoordinator(
            userCore: userCore,
            beforeRefreshFailureClearForTesting: {
                await clearAdmitted.open()
                await releaseClear.wait()
            }
        ) {
            throw NetworkError.requestFailed(NetworkWiringTestError.expectedJSONObject)
        }
        let cleanup = Task {
            await coordinator.handleRefreshFailure()
        }

        guard await XCTAssertGateOpens(
            clearAdmitted,
            "Non-terminal cleanup should be admitted before coordinator close"
        ) else {
            await releaseClear.open()
            cleanup.cancel()
            _ = await cleanup.result
            await userCore.clearSession()
            return
        }
        coordinator.close()
        await releaseClear.open()
        await cleanup.value

        let snapshot = await userCore.currentTokenSnapshot()
        XCTAssertEqual(snapshot.token?.token, "current-token")
        XCTAssertFalse(snapshot.loginRequired)
        await userCore.clearSession()
    }

    func testCloseBeforeTerminalAdmissionDoesNotConsumeFailureBindingOrClearSession() async throws {
        let userCore = UserCore.shared
        await userCore.clearSession()
        await userCore.update(token: Token(token: "current-token"))
        let generation = await userCore.sessionGeneration()
        let admissionStarted = AsyncGate()
        let releaseAdmission = AsyncGate()
        let coordinator = AppAuthSessionCoordinator(
            userCore: userCore,
            beforeNewRefreshFailureGenerationCaptureForTesting: {
                await admissionStarted.open()
                await releaseAdmission.wait()
            }
        ) {
            throw NetworkError.unauthorized(nil, data: Data())
        }
        let lease = try coordinator.acquireNetworkRequestEpochLease()
        let failureGate = TokenRefreshFailureReportGate()
        failureGate.bindSessionIfUnset(epoch: lease.epoch.rawValue, generation: generation)
        XCTAssertTrue(failureGate.markReportedIfNeeded())
        let failure = Task {
            await coordinator.handleRefreshFailure(failureReportGate: failureGate)
        }

        guard await XCTAssertGateOpens(
            admissionStarted,
            "Terminal invalidation should pause before consuming its session binding"
        ) else {
            await releaseAdmission.open()
            failure.cancel()
            _ = await failure.result
            await userCore.clearSession()
            return
        }
        coordinator.close()
        await releaseAdmission.open()
        await failure.value

        let snapshot = await userCore.currentTokenSnapshot()
        XCTAssertEqual(snapshot.token?.token, "current-token")
        XCTAssertFalse(snapshot.loginRequired)
        XCTAssertTrue(failureGate.isBoundToSession(epoch: lease.epoch.rawValue, generation: generation))
        await userCore.clearSession()
    }

    func testTerminalAdmissionDoesNotHoldLifecycleLockWhileRetiringLeaseCancellationReentersClose() async throws {
        let userCore = UserCore.shared
        await userCore.clearSession()
        await userCore.update(token: Token(token: "expired-token"))
        let generation = await userCore.sessionGeneration()
        let coordinator = AppAuthSessionCoordinator(userCore: userCore) {
            throw NetworkError.unauthorized(nil, data: Data())
        }
        let lease = try coordinator.acquireNetworkRequestEpochLease()
        let failureGate = TokenRefreshFailureReportGate()
        failureGate.bindSessionIfUnset(epoch: lease.epoch.rawValue, generation: generation)
        XCTAssertTrue(failureGate.markReportedIfNeeded())
        let closeReturned = DispatchSemaphore(value: 0)
        let cancellationObservedClose = DispatchSemaphore(value: 0)
        lease.installCancellation {
            DispatchQueue.global().async {
                coordinator.close()
                closeReturned.signal()
            }
            if closeReturned.wait(timeout: .now() + 0.2) == .success {
                cancellationObservedClose.signal()
            }
        }

        let failure = Task {
            await coordinator.handleRefreshFailure(failureReportGate: failureGate)
        }

        XCTAssertEqual(
            cancellationObservedClose.wait(timeout: .now() + 1),
            .success,
            "Lease cancellation must be able to reenter close without waiting for the lifecycle lock"
        )
        await failure.value

        let snapshot = await userCore.currentTokenSnapshot()
        XCTAssertEqual(snapshot.token?.token, "expired-token")
        XCTAssertFalse(snapshot.loginRequired)
        XCTAssertTrue(
            failureGate.isBoundToSession(epoch: lease.epoch.rawValue, generation: generation),
            "Reentrant close must win before terminal admission consumes the binding"
        )
        await userCore.clearSession()
    }

    func testAppAuthSessionCoordinatorOverlappingRefreshFailuresForSameClearPublishLoginRequiredState() async throws {
        let userCore = UserCore.shared
        await userCore.clearSession()
        await userCore.update(token: Token(token: "expired-token", expiresAt: Date().addingTimeInterval(-3600)))
        let firstClearStarted = AsyncGate()
        let secondClearStarted = AsyncGate()
        let releaseFirstClear = AsyncGate()
        let clearAttempts = ProtectedCounter()
        let coordinator = AppAuthSessionCoordinator(
            userCore: userCore,
            beforeRefreshFailureClearForTesting: {
                let attempt = await clearAttempts.incrementAndValue()
                if attempt == 1 {
                    await firstClearStarted.open()
                    await releaseFirstClear.wait()
                } else if attempt == 2 {
                    await secondClearStarted.open()
                }
            }
        ) {
            throw NetworkError.unauthorized(nil, data: Data())
        }
        let firstFailure = Task {
            await coordinator.handleRefreshFailure()
        }

        do {
            guard await XCTAssertGateOpens(
                firstClearStarted,
                "First refresh failure should reach session clear before the overlapping failure starts"
            ) else {
                await releaseFirstClear.open()
                firstFailure.cancel()
                _ = await firstFailure.result
                await userCore.clearSession()
                return
            }
            let secondFailure = Task {
                await coordinator.handleRefreshFailure()
            }
            guard await XCTAssertGateOpens(
                secondClearStarted,
                "Overlapping refresh failure should join the pending clear"
            ) else {
                await releaseFirstClear.open()
                firstFailure.cancel()
                secondFailure.cancel()
                _ = await firstFailure.result
                _ = await secondFailure.result
                await userCore.clearSession()
                return
            }

            await releaseFirstClear.open()
            await firstFailure.value
            await secondFailure.value

            let currentToken = await userCore.currentToken()
            let loginRequired = await userCore.loginRequired()
            XCTAssertNil(currentToken)
            XCTAssertTrue(loginRequired)
            await userCore.clearSession()
        } catch {
            await releaseFirstClear.open()
            firstFailure.cancel()
            _ = await firstFailure.result
            await userCore.clearSession()
            throw error
        }
    }

    func testAppAuthSessionCoordinatorRefreshFailureThatPreservesNewerTokenKeepsLoginNotRequired() async throws {
        let userCore = UserCore.shared
        await userCore.clearSession()
        await userCore.update(token: Token(token: "expired-token", expiresAt: Date().addingTimeInterval(-3600)))
        let failureClearStarted = AsyncGate()
        let releaseFailureClear = AsyncGate()
        let coordinator = AppAuthSessionCoordinator(
            userCore: userCore,
            beforeRefreshFailureClearForTesting: {
                await failureClearStarted.open()
                await releaseFailureClear.wait()
            }
        ) {
            throw NetworkError.unauthorized(nil, data: Data())
        }
        let failure = Task {
            await coordinator.handleRefreshFailure()
        }

        do {
            guard await XCTAssertGateOpens(
                failureClearStarted,
                "Refresh failure should reach session clear before replacing the token"
            ) else {
                await releaseFailureClear.open()
                failure.cancel()
                _ = await failure.result
                await userCore.clearSession()
                return
            }
            await userCore.update(token: Token(token: "newer-token", expiresAt: Date(timeIntervalSince1970: 4_102_444_800)))
            await releaseFailureClear.open()
            await failure.value

            let storedToken = await userCore.currentToken()?.token
            let loginRequired = await userCore.loginRequired()
            XCTAssertEqual(storedToken, "newer-token")
            XCTAssertFalse(loginRequired)
            await userCore.clearSession()
        } catch {
            await releaseFailureClear.open()
            failure.cancel()
            _ = await failure.result
            await userCore.clearSession()
            throw error
        }
    }

    func testAppAuthSessionCoordinatorCloseMakesRefreshFailureHandlingNoOp() async throws {
        let userCore = UserCore.shared
        await userCore.clearSession()
        await userCore.update(token: Token(token: "current-token", expiresAt: Date(timeIntervalSince1970: 4_102_444_800)))
        let clearCalls = ProtectedCounter()
        let coordinator = AppAuthSessionCoordinator(
            userCore: userCore,
            beforeRefreshFailureClearForTesting: {
                await clearCalls.increment()
            }
        ) {
            throw NetworkError.unauthorized(nil, data: Data())
        }

        coordinator.close()
        await coordinator.handleRefreshFailure()

        let storedToken = await userCore.currentToken()?.token
        let loginRequired = await userCore.loginRequired()
        let clearCallCount = await clearCalls.value
        XCTAssertEqual(storedToken, "current-token")
        XCTAssertFalse(loginRequired)
        XCTAssertEqual(clearCallCount, 0)
        await userCore.clearSession()
    }
}

private func XCTAssertThrowsErrorAsync<T>(
    _ expression: () async throws -> T,
    _ verify: (Error) -> Void,
    file: StaticString = #filePath,
    line: UInt = #line
) async {
    do {
        _ = try await expression()
        XCTFail("Expected error", file: file, line: line)
    } catch {
        verify(error)
    }
}

@discardableResult
private func XCTAssertGateOpens(
    _ gate: AsyncGate,
    _ message: String,
    timeoutNanoseconds: UInt64 = 1_000_000_000,
    file: StaticString = #filePath,
    line: UInt = #line
) async -> Bool {
    let didOpen = await gate.wait(timeoutNanoseconds: timeoutNanoseconds)
    XCTAssertTrue(didOpen, message, file: file, line: line)
    return didOpen
}

private func decodeCustom<Response: Sendable>(
    _ responseDecoder: ResponseDecoder<Response>,
    response: HTTPURLResponse,
    data: Data
) throws -> Response {
    try responseDecoder.decode(response: response, data: data)
}

private func thrownErrorAsync<T>(
    _ message: String,
    _ expression: () async throws -> T,
    file: StaticString = #filePath,
    line: UInt = #line
) async -> Error? {
    do {
        _ = try await expression()
        XCTFail(message, file: file, line: line)
        return nil
    } catch {
        return error
    }
}

private enum NetworkWiringTestError: Error {
    case expectedJSONBody
    case expectedJSONObject
    case missingAppAuthSessionRefreshFlightObserver
    case missingAppAuthSessionRefreshFailureState
    case missingAppAuthSessionCompletedAuthorizedCommitState
    case missingAppAuthSessionTransitionState
    case timedOutWaitingForRefreshWaiters(expected: Int, actual: Int)
}

private final class CancellationActionBox: @unchecked Sendable {
    private let lock = NSLock()
    private var action: (@Sendable () -> Void)?

    func set(_ action: @escaping @Sendable () -> Void) {
        lock.lock()
        self.action = action
        lock.unlock()
    }

    func cancel() {
        lock.lock()
        let action = action
        lock.unlock()
        action?()
    }
}

private func appAuthSessionTransitionInProgress(
    for coordinator: AppAuthSessionCoordinator
) throws -> Bool {
    let mirror = Mirror(reflecting: coordinator)
    guard let transitionInProgress = mirror.childValue(named: "sessionTransitionInProgress") as? Bool else {
        throw NetworkWiringTestError.missingAppAuthSessionTransitionState
    }
    return transitionInProgress
}

private func appAuthSessionCompletedAuthorizedCommitCount(
    for coordinator: AppAuthSessionCoordinator
) throws -> Int {
    let mirror = Mirror(reflecting: coordinator)
    guard let completedCommitIDs = mirror.childValue(named: "successfulAuthorizedCommitFailureGates") else {
        throw NetworkWiringTestError.missingAppAuthSessionCompletedAuthorizedCommitState
    }
    return Mirror(reflecting: completedCommitIDs).children.count
}

private struct AppAuthSessionCoordinatorRefreshFailureState {
    let refreshGeneration: UInt64
    let activeParticipantCount: Int
    let stagedSessionCount: Int
}

private func appAuthSessionCoordinatorRefreshFailureState(
    for coordinator: AppAuthSessionCoordinator
) throws -> AppAuthSessionCoordinatorRefreshFailureState {
    let mirror = Mirror(reflecting: coordinator)
    guard let refreshGeneration = mirror.childValue(named: "refreshGeneration") as? UInt64,
          let activeParticipantCount = mirror.childValue(named: "activeRefreshFailureClearCount") as? Int,
          let stagedSessions = mirror.childValue(named: "stagedLoadedSessions") else {
        throw NetworkWiringTestError.missingAppAuthSessionRefreshFailureState
    }
    return AppAuthSessionCoordinatorRefreshFailureState(
        refreshGeneration: refreshGeneration,
        activeParticipantCount: activeParticipantCount,
        stagedSessionCount: Mirror(reflecting: stagedSessions).children.count
    )
}

private enum CancellationWaitOutcome: Equatable {
    case cancelled
    case completed
    case otherError
    case timedOut
}

private func jwtDetail(token: String, expiresAtUnixSeconds: Int64) -> JwtDetail {
    JwtDetail(
        token: token,
        tokenType: "Bearer",
        expiresAtUnixSeconds: expiresAtUnixSeconds
    )
}

private actor QueuedTokenRefreshLoader {
    private var tokens: [JwtDetail]

    init(tokens: [JwtDetail]) {
        self.tokens = tokens
    }

    func load() async throws -> JwtDetail {
        guard !tokens.isEmpty else {
            throw NetworkError.invalidRequest(reason: "No queued token")
        }
        return tokens.removeFirst()
    }
}

private struct AppAuthSessionRefreshFlightObserver {
    let session: CoordinatedAuthSession
    let coordinator: TokenRefreshCoordinator
    let scope: TokenRefreshScope
}

private func appAuthSessionRefreshFlightObserver(
    for coordinator: AppAuthSessionCoordinator
) throws -> AppAuthSessionRefreshFlightObserver {
    let appCoordinatorMirror = Mirror(reflecting: coordinator)
    guard let coordinatedSessionValue = appCoordinatorMirror.childValue(named: "coordinatedSession"),
          let coordinatedSession = unwrapOptional(coordinatedSessionValue) as? CoordinatedAuthSession else {
        throw NetworkWiringTestError.missingAppAuthSessionRefreshFlightObserver
    }

    let sessionMirror = Mirror(reflecting: coordinatedSession)
    guard let refreshCoordinator = sessionMirror.childValue(named: "refreshCoordinator") as? TokenRefreshCoordinator,
          let refreshScope = sessionMirror.childValue(named: "refreshScope") as? TokenRefreshScope else {
        throw NetworkWiringTestError.missingAppAuthSessionRefreshFlightObserver
    }

    return AppAuthSessionRefreshFlightObserver(
        session: coordinatedSession,
        coordinator: refreshCoordinator,
        scope: refreshScope
    )
}

private func waitForAppAuthRefreshWaiterCount(
    _ observer: AppAuthSessionRefreshFlightObserver,
    expectedCount: Int,
    timeoutNanoseconds: UInt64 = 1_000_000_000,
    file: StaticString = #filePath,
    line: UInt = #line
) async throws {
    let start = DispatchTime.now().uptimeNanoseconds
    while DispatchTime.now().uptimeNanoseconds - start < timeoutNanoseconds {
        if await observer.coordinator.activeWaiterCount(for: observer.scope) >= expectedCount {
            return
        }
        try await Task.sleep(nanoseconds: 1_000_000)
    }

    let actualCount = await observer.coordinator.activeWaiterCount(for: observer.scope)
    XCTFail(
        "Expected at least \(expectedCount) active refresh waiters, got \(actualCount)",
        file: file,
        line: line
    )
    throw NetworkWiringTestError.timedOutWaitingForRefreshWaiters(
        expected: expectedCount,
        actual: actualCount
    )
}

private func waitForProtectedCounter(
    _ counter: ProtectedCounter,
    expectedCount: Int,
    timeoutNanoseconds: UInt64 = 1_000_000_000,
    file: StaticString = #filePath,
    line: UInt = #line
) async {
    let start = DispatchTime.now().uptimeNanoseconds
    while DispatchTime.now().uptimeNanoseconds - start < timeoutNanoseconds {
        if await counter.value == expectedCount {
            return
        }
        try? await Task.sleep(nanoseconds: 1_000_000)
    }

    let actualCount = await counter.value
    XCTFail(
        "Expected counter \(expectedCount), got \(actualCount)",
        file: file,
        line: line
    )
}

private func unwrapOptional(_ value: Any) -> Any? {
    let mirror = Mirror(reflecting: value)
    guard mirror.displayStyle == .optional else {
        return value
    }
    return mirror.children.first?.value
}

private extension Mirror {
    func childValue(named name: String) -> Any? {
        children.first { $0.label == name }?.value
    }
}

private func cancelAndDrain<T>(_ tasks: [Task<T, Error>]) async {
    for task in tasks {
        task.cancel()
    }
    for task in tasks {
        _ = try? await task.value
    }
}

private actor AsyncGate {
    private var isOpen = false
    private var continuations: [UUID: CheckedContinuation<Void, Never>] = [:]
    private var timedContinuations: [UUID: CheckedContinuation<Bool, Never>] = [:]
    private var cancelledTimedWaits: Set<UUID> = []
    private var completedTimedWaits: Set<UUID> = []

    func open() {
        isOpen = true
        let pendingContinuations = Array(continuations.values)
        let pendingTimedContinuationIDs = Array(timedContinuations.keys)
        let pendingTimedContinuations = Array(timedContinuations.values)
        continuations.removeAll()
        timedContinuations.removeAll()
        cancelledTimedWaits.removeAll()
        completedTimedWaits.removeAll()
        completedTimedWaits.formUnion(pendingTimedContinuationIDs)
        for continuation in pendingContinuations {
            continuation.resume()
        }
        for continuation in pendingTimedContinuations {
            continuation.resume(returning: true)
        }
    }

    func wait() async {
        if isOpen {
            return
        }

        let continuationID = UUID()
        await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                if isOpen {
                    continuation.resume()
                } else {
                    continuations[continuationID] = continuation
                }
            }
        } onCancel: {
            Task {
                await self.cancelWait(continuationID)
            }
        }
    }

    func wait(timeoutNanoseconds: UInt64) async -> Bool {
        if isOpen {
            return true
        }

        let continuationID = UUID()
        let timeoutTask = Task {
            do {
                try await Task.sleep(nanoseconds: timeoutNanoseconds)
            } catch {
                return
            }
            await self.cancelTimedWait(continuationID)
        }
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                if isOpen {
                    timeoutTask.cancel()
                    continuation.resume(returning: true)
                } else if cancelledTimedWaits.remove(continuationID) != nil {
                    timeoutTask.cancel()
                    continuation.resume(returning: false)
                } else {
                    timedContinuations[continuationID] = continuation
                }
            }
        } onCancel: {
            timeoutTask.cancel()
            Task {
                await self.cancelTimedWait(continuationID)
            }
        }
    }

    private func cancelWait(_ continuationID: UUID) {
        let continuation = continuations.removeValue(forKey: continuationID)
        continuation?.resume()
    }

    private func cancelTimedWait(_ continuationID: UUID) {
        if completedTimedWaits.remove(continuationID) != nil {
            return
        }
        if let continuation = timedContinuations.removeValue(forKey: continuationID) {
            continuation.resume(returning: false)
        } else {
            cancelledTimedWaits.insert(continuationID)
        }
    }
}

private actor ProtectedCounter {
    private var count = 0

    var value: Int {
        count
    }

    func increment() {
        count += 1
    }

    func incrementAndValue() -> Int {
        count += 1
        return count
    }
}

private struct StaticNetworkEnvironmentProvider: NetworkEnvironmentProviding {
    let environment: NetworkEnvironment
}

private final class SignOutURLProtocol: URLProtocol {
    static let state = SignOutURLProtocolState()

    override class func canInit(with request: URLRequest) -> Bool {
        request.url?.host == "api.mavio.test"
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        Task {
            guard let url = request.url else {
                client?.urlProtocol(self, didFailWithError: URLError(.badURL))
                return
            }
            Self.state.record(
                path: url.path,
                authorizationHeader: request.value(forHTTPHeaderField: "Authorization")
            )
            await Self.state.beforeResponse()
            if let transportErrorCode = Self.state.transportErrorCode {
                client?.urlProtocol(self, didFailWithError: URLError(transportErrorCode))
                return
            }
            let response = HTTPURLResponse(
                url: url,
                statusCode: Self.state.statusCode,
                httpVersion: nil,
                headerFields: nil
            )!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocolDidFinishLoading(self)
        }
    }

    override func stopLoading() {}
}

private final class SignOutURLProtocolState: @unchecked Sendable {
    private let lock = NSLock()
    private var paths: [String] = []
    private var authorizationHeaderValues: [String?] = []
    private var responseStatusCode = HTTPStatusCode.noContent.rawValue
    private var responseTransportErrorCode: URLError.Code?
    private var beforeResponseHook: (@Sendable () async -> Void)?

    var loadedPaths: [String] {
        lock.withLock {
            paths
        }
    }

    var authorizationHeaders: [String?] {
        lock.withLock {
            authorizationHeaderValues
        }
    }

    var statusCode: Int {
        lock.withLock {
            responseStatusCode
        }
    }

    var transportErrorCode: URLError.Code? {
        lock.withLock {
            responseTransportErrorCode
        }
    }

    func reset(
        statusCode: Int,
        transportErrorCode: URLError.Code? = nil,
        beforeResponse: (@Sendable () async -> Void)? = nil
    ) {
        lock.withLock {
            paths = []
            authorizationHeaderValues = []
            responseStatusCode = statusCode
            responseTransportErrorCode = transportErrorCode
            beforeResponseHook = beforeResponse
        }
    }

    func record(path: String, authorizationHeader: String?) {
        lock.withLock {
            paths.append(path)
            authorizationHeaderValues.append(authorizationHeader)
        }
    }

    func beforeResponse() async {
        let hook = lock.withLock {
            beforeResponseHook
        }
        await hook?()
    }
}

private final class FactoryRefreshURLProtocol: URLProtocol {
    static let state = FactoryRefreshURLProtocolState()

    override class func canInit(with request: URLRequest) -> Bool {
        request.url?.host == "refresh.custom.test"
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        guard let url = request.url else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }

        Self.state.record(url, authorizationHeader: request.value(forHTTPHeaderField: "Authorization"))
        let response = HTTPURLResponse(
            url: url,
            statusCode: HTTPStatusCode.ok.rawValue,
            httpVersion: nil,
            headerFields: nil
        )!
        let body = #"{"token":"factory-refresh-token","token_type":"Bearer","expires_at":4102444800}"#
            .data(using: .utf8)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: body)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

private final class FactoryRefreshURLProtocolState: @unchecked Sendable {
    private let lock = NSLock()
    private var urls: [URL] = []
    private var authorizationHeaderValues: [String?] = []

    var loadedURLs: [URL] {
        lock.withLock {
            urls
        }
    }

    var authorizationHeaders: [String?] {
        lock.withLock {
            authorizationHeaderValues
        }
    }

    func reset() {
        lock.withLock {
            urls = []
            authorizationHeaderValues = []
        }
    }

    func record(_ url: URL, authorizationHeader: String?) {
        lock.withLock {
            urls.append(url)
            authorizationHeaderValues.append(authorizationHeader)
        }
    }
}

private final class FactoryRefreshFailureURLProtocol: URLProtocol {
    static let state = FactoryRefreshFailureURLProtocolState()

    override class func canInit(with request: URLRequest) -> Bool {
        request.url?.host == "refresh-failure.custom.test"
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        guard let url = request.url else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }

        Self.state.record(url, authorizationHeader: request.value(forHTTPHeaderField: "Authorization"))
        Task { [client] in
            await UserCore.shared.update(token: Token(
                token: "newer-token",
                expiresAt: Date(timeIntervalSince1970: 4_102_444_800)
            ))
            let response = HTTPURLResponse(
                url: url,
                statusCode: HTTPStatusCode.unauthorized.rawValue,
                httpVersion: nil,
                headerFields: nil
            )!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocolDidFinishLoading(self)
        }
    }

    override func stopLoading() {}
}

private final class FactoryRefreshFailureURLProtocolState: @unchecked Sendable {
    private let lock = NSLock()
    private var urls: [URL] = []
    private var authorizationHeaderValues: [String?] = []

    var loadedURLs: [URL] {
        lock.withLock {
            urls
        }
    }

    var authorizationHeaders: [String?] {
        lock.withLock {
            authorizationHeaderValues
        }
    }

    func reset() {
        lock.withLock {
            urls = []
            authorizationHeaderValues = []
        }
    }

    func record(_ url: URL, authorizationHeader: String?) {
        lock.withLock {
            urls.append(url)
            authorizationHeaderValues.append(authorizationHeader)
        }
    }
}

private final class FactoryRefreshTerminalFailureURLProtocol: URLProtocol {
    static let state = FactoryRefreshTerminalFailureURLProtocolState()

    override class func canInit(with request: URLRequest) -> Bool {
        request.url?.host == "refresh-terminal-failure.custom.test"
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        guard let url = request.url else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }

        Self.state.record(url, authorizationHeader: request.value(forHTTPHeaderField: "Authorization"))
        let response = HTTPURLResponse(
            url: url,
            statusCode: HTTPStatusCode.unauthorized.rawValue,
            httpVersion: nil,
            headerFields: nil
        )!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

private final class FactoryRefreshTerminalFailureURLProtocolState: @unchecked Sendable {
    private let lock = NSLock()
    private var urls: [URL] = []
    private var authorizationHeaderValues: [String?] = []

    var loadedURLs: [URL] {
        lock.withLock {
            urls
        }
    }

    var authorizationHeaders: [String?] {
        lock.withLock {
            authorizationHeaderValues
        }
    }

    func reset() {
        lock.withLock {
            urls = []
            authorizationHeaderValues = []
        }
    }

    func record(_ url: URL, authorizationHeader: String?) {
        lock.withLock {
            urls.append(url)
            authorizationHeaderValues.append(authorizationHeader)
        }
    }
}

private final class ExternalUploadFailureURLProtocol: URLProtocol {
    static let state = ExternalUploadFailureURLProtocolState()

    override class func canInit(with request: URLRequest) -> Bool {
        request.url?.host == "storage.googleapis.com"
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        guard let url = request.url else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }

        let responseState = Self.state.response()
        let response = HTTPURLResponse(
            url: url,
            statusCode: responseState.statusCode,
            httpVersion: nil,
            headerFields: nil
        )!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: responseState.body)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

private final class ExternalUploadFailureURLProtocolState: @unchecked Sendable {
    private let lock = NSLock()
    private var statusCode = HTTPStatusCode.badRequest.rawValue
    private var body = Data()

    func reset(status: HTTPStatusCode, body: Data) {
        lock.withLock {
            statusCode = status.rawValue
            self.body = body
        }
    }

    func response() -> (statusCode: Int, body: Data) {
        lock.withLock {
            (statusCode, body)
        }
    }
}

private actor RefreshFailureTrackingAuthSession: AuthSessionRefreshing {
    struct State: Equatable {
        var currentAccessTokenCallCount = 0
        var loadCallCount = 0
        var handleRefreshFailureCallCount = 0
    }

    private let token: String
    private let nearlyExpired: Bool
    private let refreshError: Error
    private var mutableState = State()

    init(currentAccessToken: String, isAccessTokenNearlyExpired: Bool, refreshError: Error) {
        self.token = currentAccessToken
        self.nearlyExpired = isAccessTokenNearlyExpired
        self.refreshError = refreshError
    }

    var state: State {
        mutableState
    }

    func accessToken(policy: AuthTokenRefreshPolicy) async throws -> AuthSessionAccessToken {
        switch policy {
        case .reuseIfValid:
            if !nearlyExpired,
               !token.isEmpty {
                return .current(token)
            }
        case .forceRefresh:
            break
        }

        let result = try await loadRefreshedSession()
        return .refreshed(result)
    }

    func currentAccessToken() async -> String? {
        mutableState.currentAccessTokenCallCount += 1
        return token
    }

    func isAccessTokenNearlyExpired() async -> Bool {
        nearlyExpired
    }

    func loadRefreshedSession() async throws -> AuthSessionRefreshResult {
        mutableState.loadCallCount += 1
        throw refreshError
    }

    func handleRefreshFailure() async {
        mutableState.handleRefreshFailureCallCount += 1
    }
}

private actor StaticAuthSession: AuthSessionRefreshing {
    private let token: String

    init(token: String) {
        self.token = token
    }

    func accessToken(policy: AuthTokenRefreshPolicy) async throws -> AuthSessionAccessToken {
        .current(token)
    }

    func handleRefreshFailure() async {}
}

private func makeClient(managedSession: ManagedURLSession) -> NetworkClient {
    NetworkClient(
        environment: try! NetworkEnvironment(
            baseURL: URL(string: "https://api.mavio.test")!,
            isDebug: false
        ),
        authSession: nil,
        deviceInfo: StaticDeviceInfoProvider(
            appCode: "com.mavio.test",
            appVersion: "1.0",
            appPlatform: "iPhone",
            appPlatformVersion: "26.0.0"
        ),
        logger: NoopNetworkLogger(),
        managedSession: managedSession
    )
}

private func makeSignOutTestClient(userCore: UserCore = .shared) throws -> NetworkClient {
    try makeSignOutTestClientAndCoordinator(userCore: userCore).client
}

private func makeSignOutTestClientAndCoordinator(userCore: UserCore = .shared) throws -> (
    client: NetworkClient,
    coordinator: AppAuthSessionCoordinator
) {
    let managedSession = URLSessionNetworkSession.makeCustomSession {
        $0.protocolClasses = [SignOutURLProtocol.self]
    }
    let dependencies = MavioAPIClient.Dependencies(
        environmentProvider: StaticNetworkEnvironmentProvider(
            environment: try NetworkEnvironment(
                baseURL: URL(string: "https://api.mavio.test")!,
                isDebug: false
            )
        ),
        deviceInfoProvider: StaticDeviceInfoProvider(
            appCode: "com.mavio.test",
            appVersion: "1.0",
            appPlatform: "iPhone",
            appPlatformVersion: "26.0.0"
        ),
        userCore: userCore,
        logger: NoopNetworkLogger(),
        managedSession: managedSession
    )
    return (
        client: MavioAPIClient.makeClient(dependencies: dependencies),
        coordinator: dependencies.authSession as! AppAuthSessionCoordinator
    )
}

private func makeFacadeTestCoordinator(userCore: UserCore) -> AppAuthSessionCoordinator {
    AppAuthSessionCoordinator(userCore: userCore) {
        jwtDetail(token: "unused-refresh-token", expiresAtUnixSeconds: 4_102_444_800)
    }
}

private func appAuthSessionFixtureCases() throws -> [AppAuthSessionFixtureCase] {
    let testFileURL = URL(fileURLWithPath: #filePath)
    let repositoryRoot = testFileURL
        .deletingLastPathComponent()
        .deletingLastPathComponent()
    let fixtureURL = repositoryRoot
        .appendingPathComponent("NetworkContractFixtures", isDirectory: true)
        .appendingPathComponent("app-auth-session.json", isDirectory: false)
    let data = try Data(contentsOf: fixtureURL)
    let envelope = try JSONDecoder().decode(AppAuthSessionFixtureEnvelope.self, from: data)
    return envelope.cases
}

private struct AppAuthSessionFixtureEnvelope: Decodable {
    let version: Int
    let cases: [AppAuthSessionFixtureCase]
}

private struct AppAuthSessionFixtureCase: Decodable {
    let name: String
    let operation: String
    let initialToken: String
    let initialExpiresAtUnixSeconds: Int
    let responseStatus: Int
    let replacementTokenBeforeResponse: String?
    let replacementExpiresAtUnixSeconds: Int?
    let expectedStoredToken: String?
    let expectedLoginRequired: Bool
    let expectedLoadedPaths: [String]
    let expectedAuthorizationHeaders: [String]
}

@available(macOS, deprecated: 10.15)
private final class AppRecordingURLSession: URLSession, @unchecked Sendable {
    private let lock = NSLock()
    private var invalidateAndCancelCalls = 0
    private var finishTasksAndInvalidateCalls = 0

    var invalidateAndCancelCallCount: Int {
        lock.withLock {
            invalidateAndCancelCalls
        }
    }

    var finishTasksAndInvalidateCallCount: Int {
        lock.withLock {
            finishTasksAndInvalidateCalls
        }
    }

    override func invalidateAndCancel() {
        lock.withLock {
            invalidateAndCancelCalls += 1
        }
    }

    override func finishTasksAndInvalidate() {
        lock.withLock {
            finishTasksAndInvalidateCalls += 1
        }
    }
}

private func appNetworkClientSource() throws -> String {
    let testFileURL = URL(fileURLWithPath: #filePath)
    let sourceURL = testFileURL
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appendingPathComponent("Mavio/Networking/NetworkClient.swift")
    return try String(contentsOf: sourceURL, encoding: .utf8)
}

private func contentViewSource() throws -> String {
    let testFileURL = URL(fileURLWithPath: #filePath)
    let sourceURL = testFileURL
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appendingPathComponent("Mavio/App/ContentView.swift")
    return try String(contentsOf: sourceURL, encoding: .utf8)
}

private func appNetworkLoggerSource() throws -> String {
    let testFileURL = URL(fileURLWithPath: #filePath)
    let sourceURL = testFileURL
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appendingPathComponent("Mavio/Networking/AppNetworkLogger.swift")
    return try String(contentsOf: sourceURL, encoding: .utf8)
}

private func appNetworkEnvironmentProviderSource() throws -> String {
    let testFileURL = URL(fileURLWithPath: #filePath)
    let sourceURL = testFileURL
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appendingPathComponent("Mavio/Networking/AppNetworkEnvironmentProvider.swift")
    return try String(contentsOf: sourceURL, encoding: .utf8)
}

private func appDeviceInfoProviderSource() throws -> String {
    let testFileURL = URL(fileURLWithPath: #filePath)
    let sourceURL = testFileURL
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appendingPathComponent("Mavio/Networking/AppDeviceInfoProvider.swift")
    return try String(contentsOf: sourceURL, encoding: .utf8)
}

private func appAuthSessionCoordinatorSource() throws -> String {
    let testFileURL = URL(fileURLWithPath: #filePath)
    let sourceURL = testFileURL
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appendingPathComponent("Mavio/Networking/AppAuthSessionCoordinator.swift")
    return try String(contentsOf: sourceURL, encoding: .utf8)
}

private final class FailureReportGateBox: @unchecked Sendable {
    private let lock = NSLock()
    private var storedValue: TokenRefreshFailureReportGate?

    var value: TokenRefreshFailureReportGate? {
        lock.withLock { storedValue }
    }

    func store(_ value: TokenRefreshFailureReportGate?) {
        lock.withLock {
            storedValue = value
        }
    }
}

private func userCoreSource() throws -> String {
    let testFileURL = URL(fileURLWithPath: #filePath)
    let sourceURL = testFileURL
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appendingPathComponent("Mavio/Domain/UserCore.swift")
    return try String(contentsOf: sourceURL, encoding: .utf8)
}

private func repositoryRoot() -> URL {
    URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
}

private func sourceFiles(under directory: URL) throws -> [URL] {
    let enumerator = FileManager.default.enumerator(
        at: directory,
        includingPropertiesForKeys: [.isRegularFileKey]
    )
    return try (enumerator?.compactMap { item in
        guard let url = item as? URL, url.pathExtension == "swift" else {
            return nil
        }
        let values = try url.resourceValues(forKeys: [.isRegularFileKey])
        return values.isRegularFile == true ? url : nil
    } ?? [])
}

private func appRequestSource(named fileName: String) throws -> String {
    let testFileURL = URL(fileURLWithPath: #filePath)
    let sourceURL = testFileURL
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appendingPathComponent("Mavio/Requests/\(fileName)")
    return try String(contentsOf: sourceURL, encoding: .utf8)
}

@MainActor
private func waitForAppSessionViewState(
    _ state: AppSessionViewState,
    toEqual expected: AppSessionViewState.DisplayState,
    file: StaticString = #filePath,
    line: UInt = #line
) async {
    for _ in 0..<100 {
        if state.displayState == expected {
            return
        }
        await Task.yield()
    }
    XCTFail(
        "Timed out waiting for AppSessionViewState \(expected); current state is \(state.displayState)",
        file: file,
        line: line
    )
}

@MainActor
private func waitForRenderedBranch(
    _ expected: ContentView.Branch,
    in currentBranch: () -> ContentView.Branch?,
    file: StaticString = #filePath,
    line: UInt = #line
) async {
    for _ in 0..<100 {
        if currentBranch() == expected {
            return
        }
        await Task.yield()
    }
    XCTFail(
        "Timed out waiting for rendered ContentView branch \(expected); current branch is \(String(describing: currentBranch()))",
        file: file,
        line: line
    )
}

private extension String {
    func matches(_ pattern: String) -> Bool {
        range(of: pattern, options: .regularExpression) != nil
    }

    func matchCount(for pattern: String) -> Int {
        let regex = try! NSRegularExpression(pattern: pattern)
        let range = NSRange(startIndex..<endIndex, in: self)
        return regex.numberOfMatches(in: self, range: range)
    }

    func slice(from start: String, to end: String) -> String? {
        guard let startRange = range(of: start),
              let endRange = range(of: end, range: startRange.upperBound..<endIndex) else {
            return nil
        }
        return String(self[startRange.lowerBound..<endRange.lowerBound])
    }

    func prefix(before marker: String) -> String? {
        guard let markerRange = range(of: marker) else {
            return nil
        }
        return String(self[startIndex..<markerRange.lowerBound])
    }

    func staticFunctionBody(named functionName: String) -> String? {
        guard let signatureRange = range(
            of: #"\bstatic\s+func\s+\#(functionName)\b"#,
            options: .regularExpression
        ) else {
            return nil
        }

        guard let openingBrace = self[signatureRange.upperBound...].firstIndex(of: "{") else {
            return nil
        }

        var depth = 0
        var index = openingBrace
        while index < endIndex {
            let character = self[index]
            if character == "{" {
                depth += 1
            } else if character == "}" {
                depth -= 1
                if depth == 0 {
                    return String(self[self.index(after: openingBrace)..<index])
                }
            }
            index = self.index(after: index)
        }

        return nil
    }
}

private func jsonBodyObject(from task: NetworkTask) throws -> [String: Any] {
    guard case .body(.json(let body)) = task else {
        throw NetworkWiringTestError.expectedJSONBody
    }

    let data = try JSONEncoder().encode(body)
    guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
        throw NetworkWiringTestError.expectedJSONObject
    }

    return object
}

private func temporaryUploadFile(
    data: Data,
    fileExtension: String = "mp4"
) throws -> URL {
    let fileURL = FileManager.default.temporaryDirectory
        .appendingPathComponent(UUID().uuidString)
        .appendingPathExtension(fileExtension)
    try data.write(to: fileURL)
    return fileURL
}
