# Domain Docs

How the engineering skills should consume this repo's domain documentation when exploring the codebase.

## Layout

This is a single-context repo.

Before exploring, read these if they exist:

- `CONTEXT.md` at the repo root
- `docs/adr/` for architectural decisions touching the area being changed

If those files do not exist, proceed silently. For current network work, use these sources as domain context:

- `docs/superpowers/issues/`
- `docs/superpowers/specs/`
- `docs/superpowers/plans/`
- `Packages/MavioNetwork/Sources/MavioNetwork/`
- `Mavio/Networking/`
- `Mavio/Requests/`

## Vocabulary

When naming issues, tests, specs, or implementation units, prefer the vocabulary already used in the network package: endpoint, destination, auth session, token refresh flight, managed session, response body limit, replay policy, and upload progress.

## ADR conflicts

If future output contradicts an ADR or documented network plan, surface the conflict explicitly rather than silently overriding it.
