# iOS Auth And CI Gate Hardening Design

## Auth Token Access

`AppAuthSessionCoordinator` is the source of truth for app auth state. Every current-token return path must re-read `UserCore` after the coordinated session supplies a token. If `UserCore` is login-required, missing a token, closed, or has moved to a newer token, the coordinator must not return the stale token.

Refresh results remain allowed through the existing authorized-commit path.

## Login/Auth Commit

Auth response commit must be causally bound to the session generation visible when the auth request was started.

API shape:

- `MavioAPIClient.beginAuthSessionCommit()` captures the current generation.
- `MavioAPIClient.commitAuthSession(_:expectedSessionGeneration:)` commits only if that generation is still current.
- The legacy no-context commit is unavailable because it cannot distinguish a valid response from a stale response.

## CI Gates

The app XCTest required list in `validate-network-ci-config.rb` must match the runner guard list. The SwiftPM package test phase must have its own structured guard so skipped or renamed critical package tests cannot pass silently.

Package coverage keeps aggregate coverage and adds explicit coverage checks for critical runtime files.
