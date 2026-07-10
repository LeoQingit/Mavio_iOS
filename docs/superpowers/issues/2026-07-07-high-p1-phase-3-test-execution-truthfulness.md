Status: ready-for-agent

## What to build

Make iOS and Android network gates prove that required XCTest/JUnit tests actually executed, did not all skip, and did not pass through forged log strings or failed XML testcases.

## Acceptance criteria

- [ ] iOS app unit gate rejects all-skipped XCTest runs.
- [ ] iOS real-backend gate validates structured result identifiers rather than log strings only.
- [ ] Android real-backend JUnit guard rejects failure/error testcases.
- [ ] Android unit gate proves expected JUnit test execution for network modules.

## Blocked by

None - can start immediately.
