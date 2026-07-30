Status: complete

## What to build

Convert upload timeout connectivity semantics from prose into a structured shared fixture and assert it on both platforms.

## Acceptance criteria

- [x] `upload-timeout-profile.json` records iOS `URLSession` connectivity-wait semantics as explicit fields.
- [x] The same fixture records Android OkHttp call-timeout/fail-fast semantics as explicit fields.
- [x] iOS and Android fixture tests assert exact fields and budgets.
- [x] iOS and Android fixture files remain byte-for-byte mirrored.
- [x] Contract docs describe these intentional differences without touching deferred URL input-defense work.

## Blocked by

Complete.

## Completion notes

- `diff -qr NetworkContractFixtures /Users/leoqin/Developer/Mavio/mavio_android/mavio-network/src/test/resources/NetworkContractFixtures` passed.
- iOS and Android runtime fixture tests passed.
