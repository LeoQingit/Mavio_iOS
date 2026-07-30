# Network Red-Team Remediation Batch 9

Status: ready-for-agent
Label: ready-for-agent

## What to build

Close the latest accepted multi-agent review findings across iOS and Android network/auth runtime and CI trust. Preserve the accepted policies: do not change URL/host/path/baseURL input defenses, do not add a Gemini memory-backed hard cap, and keep unknown refresh failure with an old token as fallback-until-next-401.

## Acceptance criteria

- [ ] iOS branch protection verifier rejects GitHub rulesets in `evaluate` mode and has mocked verifier tests.
- [ ] iOS CODEOWNERS and CI validator cover the Xcode project, submodule config, and MavioNetwork package pin trust roots.
- [ ] iOS production refresh-client path has behavior coverage proving terminal refresh failure drives login-required.
- [ ] Android production refresh-client path has behavior coverage proving terminal refresh failure drives login-required.
- [ ] Production logout/session terminal clearing does not leave the app in a normal authenticated shell with no token.
- [ ] Android `loginRequired` state cannot continue sending an older bearer token.
- [ ] Android initial upload progress callback exceptions are best-effort and do not abort uploads, except cancellation.
- [ ] Android terminal auth refresh failures are not retried three times.
- [ ] Targeted iOS and Android tests pass.

## Blocked by

None - can start immediately.
