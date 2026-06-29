# Upload File Consistency Check

Status: closed

## What to build

Ensure file-backed uploads whose request headers are derived from a local file snapshot still upload the same regular file size at send time. This prevents a stale `Content-Length` from being paired with a changed file.

## Acceptance criteria

- [x] File-backed direct upload records expected size when building the endpoint.
- [x] Sending fails fast if the file is missing.
- [x] Sending fails fast if the file is no longer a regular file.
- [x] Sending fails fast if the file size changed after endpoint creation.
- [x] `.uploadData` behavior is unchanged.
- [x] Successful unchanged file upload still works.

## Blocked by

None - can start immediately.

## Resolution

Closed as already satisfied by current implementation and tests.

Evidence:

- `GeminiUploadEndpoints.directFileUpload(uploadURL:fileURL:)` snapshots the file size with `FileManager.attributesOfItem` and stores the same size in both `Content-Length` and `UploadOptions.expectedFileSize`.
- `EndpointPipeline.performUpload` validates file-backed uploads before entering transport when `expectedFileSize` is present.
- `EndpointPipeline.validateUploadFile` fails before send when the file is missing, is not a regular file, or has a size different from the endpoint snapshot.
- The validation is gated to `UploadBody.file`; `.uploadData` continues to use the existing data upload path.
- Existing URLSession-backed tests cover successful unchanged file upload behavior.

Verification:

```sh
swift test --package-path Packages/MavioNetwork --filter 'NetworkPipelineTests/(testUploadFileWithExpectedSizeFailsWhenFileSizeChangesBeforeSend|testUploadFileWithExpectedSizeFailsWhenFileIsMissingBeforeSend|testUploadFileWithExpectedSizeFailsWhenFileIsNotRegularBeforeSend|testCollectedUploadFileWithExpectedSizeFailsBeforeSendWhenSizeChanges|testManagedSessionUploadDataBodyReachesURLSessionBackedProtocol|testManagedSessionUploadFileBodyReachesURLSessionBackedProtocol|testURLSessionUploadFileWithProgressReportsCompletion)'
xcodebuild test -project Mavio.xcodeproj -scheme Mavio -destination 'platform=iOS Simulator,name=iPhone 17,OS=26.5' -only-testing:MavioTests/NetworkWiringTests/testGeminiDirectFileUploadStoresExpectedFileSizeInUploadOptions -only-testing:MavioTests/NetworkWiringTests/testGeminiDirectFileUploadThrowingFactoryUsesUploadFileTask -only-testing:MavioTests/NetworkWiringTests/testGeminiDirectFileUploadRejectsMissingLocalFile -only-testing:MavioTests/NetworkWiringTests/testGeminiDirectFileUploadRejectsNonRegularLocalFile CODE_SIGNING_ALLOWED=NO
```

Results:

- SwiftPM focused tests: 6 selected tests executed, 0 failures. The unmatched filter name was harmless; the successful unchanged file upload path is covered by `testManagedSessionUploadFileBodyReachesURLSessionBackedProtocol`.
- Xcode targeted app tests: 4 tests passed, `** TEST SUCCEEDED **`.
