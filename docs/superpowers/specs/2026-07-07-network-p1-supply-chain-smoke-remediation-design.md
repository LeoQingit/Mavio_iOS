# Network P1 Supply Chain and Smoke Remediation Design

## Context

The latest multi-agent review found four P1 issues that are in scope for local code changes:

- `Tools/MavioBackendSmoke` defaults to cleartext HTTP while sending verification codes, password hashes, and bearer tokens.
- Gradle strict dependency verification validators can accept workflows where `--dependency-verification strict` is present in nearby text rather than on the executed Gradle command.
- Workflow validators do not reject mutable GitHub Action refs globally.
- Android CI validation does not cover all dependency lock/checksum artifacts for local drift.

The known external `Mavio_Android` GitHub branch protection limitation remains explicitly out of scope for this pass.

## Design

Keep the fixes narrow and fail-closed:

- Backend smoke defaults to `https://testing.api.mavio.ai:9000`. Explicit HTTP base URLs require `MAVIO_ALLOW_CLEARTEXT_REAL_BACKEND=1`, matching iOS XCTest and Android real-backend runners.
- Gradle dependency verification validators must parse the actual Gradle command block. The strict flag and required tasks must be part of the same executable `./gradlew` invocation.
- Workflow validators must scan every `uses:` value and require an immutable full 40-character SHA ref.
- Android local CI validation must fail on untracked or modified dependency-control artifacts, including lockfiles, verification metadata, wrapper properties, and fixture manifests in both root and `mavio-network`.

## Testing

- Swift backend smoke unit tests cover HTTPS default and HTTP opt-in rejection/acceptance.
- Android validator test fixtures cover strict flag in `echo`/text after a non-strict Gradle command.
- iOS Ruby validator covers mutable action ref detection through workflow parsing.
- Android shell validator probes modified/untracked artifact detection through existing local validation paths.

## Non-Goals

- No app runtime URL/host/path/baseURL input-defense changes.
- No public API changes.
- No Android remote branch protection changes.
- No broad workflow refactor.
