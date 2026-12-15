# syntax=docker/dockerfile:1
#
# Local container build for practice. Production is Vercel's Go preset (ADR 0008);
# nothing here changes how the API is deployed.
#
#   docker build -t stock-flow-api .                  # the API image (last stage)
#   docker build --target migrate -t stock-flow-migrate .   # goose, for compose

FROM golang:1.27 AS build
WORKDIR /src

# Dependencies first, so this layer is cached until go.mod or go.sum change.
COPY go.mod go.sum ./
RUN go mod download

COPY . .
# CGO off gives a static binary that runs on a minimal base image with no libc.
RUN CGO_ENABLED=0 go build -trimpath -ldflags="-s -w" -o /out/api ./cmd/api

# Applies db/migrations with the goose pinned in go.mod (ADR 0004, 0007).
# Configure it with GOOSE_DRIVER, GOOSE_DBSTRING; the command is up, down or status.
FROM build AS migrate
ENV GOOSE_MIGRATION_DIR=db/migrations
ENTRYPOINT ["go", "tool", "goose"]

# Final image: the binary only. No shell, no package manager, runs as a non-root user.
FROM gcr.io/distroless/static:nonroot
COPY --from=build /out/api /api
# The base image already defaults to this user; stating it here keeps the intent in
# the file and satisfies trivy's DS-0002 (ADR 0027).
USER nonroot:nonroot
EXPOSE 8080
ENTRYPOINT ["/api"]
