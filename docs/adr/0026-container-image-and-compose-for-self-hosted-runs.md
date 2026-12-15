# 0026: A container image and a Compose stack for local and self-hosted runs

Status: Accepted
Date: 2026-12-15
Affects: api
Authorised by: The requirements owner's request of 2026-12-15, in a Claude Code session, to practise deploying the API on a Linux server over SSH (`git pull`, build, run). The owner authorised merging this pull request only.

## Context

Production is Vercel's Go Framework Preset (ADR 0008, 0016), deployed only by `deploy.yml` (ADR 0017). The repository had no container definition. The owner wants to practise what a self-hosted deploy involves: log in to a Linux server, pull the repository, build and run it.

## Decision

- **`Dockerfile`**, three stages. `build` compiles `./cmd/api` as a static binary (`CGO_ENABLED=0`). `migrate` reuses `build` and runs the goose pinned in `go.mod` (ADR 0004, 0007), configured through `GOOSE_DRIVER` and `GOOSE_DBSTRING`. The last stage is `gcr.io/distroless/static:nonroot` holding the binary only, so the default `docker build` produces the API image: no shell, no package manager, a non-root user.
- **`compose.yaml`** runs three services: `db` (Postgres 17, no published port), `migrate` (a one-shot job that must finish before the API starts, so migrations still run once per deploy, ADR 0007) and `api`. The API is published on `127.0.0.1:8080` only.
- **`.dockerignore`** keeps `.env` and `.env.*` (except `.env.example`), `.git`, `.worktrees`, agent folders and docs out of the build context, so a secret cannot reach an image layer.
- The database password in `compose.yaml` is a literal for a throwaway local database. It is never a real credential. Real credentials come from `.env` or the host's secret store.
- Production does not change. Vercel and `deploy.yml` stay the only production path (ADR 0017). The image is not published to a registry.

## Consequences

- `cmd/api` now has a second way to run. CI does not build the image, so the Dockerfile can drift unnoticed. It was verified by hand: `docker compose up --build` applied all migrations (goose version 17) and `GET /health` answered 200, which queries the database (ADR 0010).
- Docker writes its own firewall rules for published ports, and they bypass a host firewall such as `ufw`. Hence `127.0.0.1` in `compose.yaml`: a host that serves the API publicly must put a reverse proxy in front instead of publishing the port.
- `sslmode=disable` in the Compose connection strings is acceptable only because the database is reachable from the Compose network alone. A database reached over the internet, such as Supabase, must not copy it.
- The base images `golang:1.27` and `postgres:17` are tags, not digests. Pin them by digest before this runs anywhere that matters.

## Alternatives considered

- A Debian or Alpine final image: it adds a shell and a package manager as attack surface, and nothing needs them while CGO is off.
- Running migrations when the API starts: it breaks "migrate once per deploy" (ADR 0007).
- Publishing the database port for tooling: not needed, `docker compose exec db psql` reaches it.
