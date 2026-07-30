Status: ready-for-agent

## What to build

Harden Android network CI validation so root Gradle wrapper files cannot be modified after early wrapper validation and then used by later network gates.

## Acceptance criteria

- [ ] Root `gradlew`, `gradlew.bat`, and `gradle/wrapper/gradle-wrapper.jar` are included in final drift protection.
- [ ] The network CI validator fails if any of those files are dirty before final Gradle gates.
- [ ] Existing clean wrapper state passes.

## Blocked by

None - can start immediately.
