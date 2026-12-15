# 0027: Scan for secrets and known vulnerabilities in CI

Status: Accepted
Date: 2026-12-15
Affects: api
Authorised by: The requirements owner's request of 2026-12-15, in a Claude Code session, to add security scanning (gitleaks and trivy) to this repository's CI. Merging remains a separate authorisation.

## Context

`ci.yml` checks formatting, tests and generated code (ADR 0017) but nothing looks for a committed secret or a dependency with a published CVE. The repository is public, so a leaked secret is readable by everyone, including from old commits. ADR 0026 added a container image, which can carry operating-system packages with their own CVEs.

A first scan of `main` found: no secrets in the 83 commits that carry a diff; one HIGH finding in the `Dockerfile` (DS-0002, no `USER` statement, although the image already ran as UID 65532); and one HIGH CVE in `golang.org/x/net` v0.61.0 (fixed in 0.62.0) that is in the `go.mod` module graph but not in the built binary. The built image had no HIGH or CRITICAL findings.

## Decision

- **`.github/workflows/security.yml`** runs on pull requests, pushes to `main`, a weekly schedule and by hand. It is separate from `ci.yml`.
- **gitleaks** scans the full git history and blocks on any leak. Output is redacted.
- **trivy** blocks on HIGH or CRITICAL findings in two places: misconfigurations in the `Dockerfile` and secrets in any file (`compose.yaml` is not among the targets trivy reports, so its settings stay a review item), and the built image (fixable CVEs only, `--ignore-unfixed`). Dependency CVEs in `go.mod` are reported but do not block, because `go.mod` also lists development tools that never ship (ADR 0004). They are fixed in their own pull request.
- The scanners run as Docker images pinned to a version (gitleaks v8.30.1, trivy 0.77.0), not as third-party GitHub Actions. The image is scanned from a tar file, so no Docker socket is mounted into the scanner.
- The `Dockerfile` states `USER nonroot:nonroot` in its final stage.

## Consequences

- A pull request can fail for a CVE published after its last commit. Re-run it, or fix the dependency; the weekly run also surfaces such CVEs on `main`.
- A pinned scanner does not update itself. Raising a tag is a one-line pull request.
- The report-only dependency step can be ignored. Someone has to read it.
- The `x/net` finding stays open until the dependency is raised in a separate change.
- Findings that are false positives need an explicit ignore file with a reason and a date. None exists yet.

## Alternatives considered

- Third-party actions (`gitleaks-action`, `trivy-action`): less to write, but their code runs with the repository token, and a moved tag changes what runs without a change here.
- Blocking on every `go.mod` finding: it would fail on development tools that never ship.
- Dependabot or Renovate: complementary (they open the fix, a scan finds the problem) but a separate decision.
