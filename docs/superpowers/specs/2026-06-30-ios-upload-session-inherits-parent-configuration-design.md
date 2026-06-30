# iOS Upload Session Inherits Parent Configuration Design

## Goal

Per-upload URLSession instances must not silently drop the parent managed session's security and runtime policy when applying upload-optimized timeout profiles.

## Decisions

- Keep the existing per-upload session lifecycle and `finishTasksAndInvalidate()` cleanup.
- Build the upload session from the selected upload `SessionConfiguration`, then copy parent `URLSessionConfiguration` policy that should remain stable across ordinary requests and upload requests.
- Copy these parent values: `protocolClasses`, `waitsForConnectivity`, `allowsCellularAccess`, `allowsExpensiveNetworkAccess`, `allowsConstrainedNetworkAccess`, TLS min/max where available, `requestCachePolicy`, `urlCache`, `networkServiceType`, cookie behavior/storage/accept policy, `httpMaximumConnectionsPerHost`, and `urlCredentialStorage`.
- Re-apply the upload timeout profile after copying parent policy so GCS and Gemini retain their long request/resource budgets.

## Non-Goals

- Do not change Android behavior.
- Do not change which endpoints select upload timeout profiles.
- Do not add background upload support.
- Do not change URL, host, baseURL, path, retry, replay, or logging behavior.

## Test Strategy

- Add a focused iOS package test that creates a parent managed session with distinct runtime policy values, makes an upload session with `.largeFileUploadOptimized`, and asserts parent policy is inherited while timeout values come from the upload profile.
- Keep the existing source-shape test proving dedicated upload sessions are invalidated with `finishTasksAndInvalidate()`.
