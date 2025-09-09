# GTFS Loader

Small Go service that subscribes to a NATS subject and, for each message, launches a GTFS importer Docker image to load data into Postgres.

The repo includes a `run.sh` helper that builds and runs the service in Docker and wires through your `.env` configuration automatically.

## Quick Start

- Install prerequisites: Docker, NATS (server or access to one), Go (optional for local dev).
- Copy or create `.env` with NATS and Postgres settings (details below).
- Run the helper script: `./run.sh` (builds image, starts container, shows status).
- Publish a test message to NATS and watch logs.

## What It Does

- Subscribes to NATS subject from `NATS_SUBJECT` (default `gtfs.load`).
- Expects JSON messages with fields: `url` (GTFS zip) and `city` (db prefix).
- Spawns the GTFS importer image configured by `GTFS_IMPORTER_IMAGE` with Postgres env vars.

## Message Format

- Required fields: `url`, `city`
- Example publish with the `nats` CLI:
  - `nats pub gtfs.load '{"url":"https://example.com/gtfs.zip","city":"mycity"}' --server nats://localhost:4222`

## Environment Variables

- NATS
  - `NATS_URL`: server URL (default `nats://localhost:4222`)
  - `NATS_SUBJECT`: subscribe subject (default `gtfs.load`)
  - `NATS_USER`/`NATS_PASS`: optional basic auth
  - `NATS_TOKEN`: optional token auth
- GTFS Importer
  - `GTFS_IMPORTER_IMAGE`: importer image
    - Default if unset: `ghcr.io/mobidata-bw/postgis-gtfs-importer:v4`
    - New v5 image available: `ponytojas/postgis-gtfs-importer:v5` (recommended). This project depends on <https://github.com/mobidata-bw/postgis-gtfs-importer>; set this env var in `.env` to use v5.
- Postgres (forwarded to importer)
  - `PGHOST`, `PGPORT`, `PGUSER`, `PGPASSWORD`, `PGDATABASE`, `PGSSLMODE`

Tip: `./run.sh` will create a starter `.env` if missing and open it for you.

## Sample .env

```bash
# NATS Configuration
NATS_URL=nats://localhost:4222
NATS_SUBJECT=gtfs.load
# NATS_USER=
# NATS_PASS=
# NATS_TOKEN=

# GTFS Importer Configuration
# Default if unset is v4; to use v5 set:
GTFS_IMPORTER_IMAGE=ponytojas/postgis-gtfs-importer:v5

# PostgreSQL Configuration
PGHOST=localhost
PGPORT=5432
PGUSER=postgres
# PGPASSWORD=
# PGDATABASE=
PGSSLMODE=prefer
```

## Run With Docker (recommended)

- Build and run: `./run.sh`
  - Checks Docker, ensures `.env` exists, builds the image, starts the container, prints status and recent logs.
- Show logs: `./run.sh logs`
- Show status: `./run.sh status`
- Stop: `./run.sh stop`
- Start existing: `./run.sh start`
- Restart: `./run.sh restart`
- Rebuild only: `./run.sh build`
- Cleanup (stop and remove container): `./run.sh cleanup`
- Help: `./run.sh help`

Notes:

- The container talks to the host Docker (`/var/run/docker.sock`) to run the importer image. The script mounts the socket and grants the needed group access automatically.
- A Docker network `gtfs-network` is created on first run and reused.
- The service stores temporary files under `/app/gtfs-tmp` inside the container and cleans them up after each import.

## Run Locally (Go)

- Install deps: `go mod download`
- Run without building: `go run ./cmd`
- Build a local binary: `go build -o gtfs-loader ./cmd/main.go` then run `./gtfs-loader`

Ensure Docker is available locally as the app invokes `docker run` for the importer even in local mode.

## Publish a Test Job

- With a local NATS server (example): `docker run -p 4222:4222 nats:2`
- Publish a message:
  - `nats pub gtfs.load '{"url":"https://example.com/gtfs.zip","city":"demo"}' --server nats://localhost:4222`
- Watch logs:
  - Docker mode: `./run.sh logs`
  - Local mode: service stdout

## Troubleshooting

- Docker not running: start Docker Desktop or your Docker daemon.
- `.env` missing: `./run.sh` creates a template and opens it; fill in Postgres and NATS values, then rerun.
- No permission to access Docker socket: use the `run.sh` flow; it maps the socket and aligns group permissions automatically inside the container.
- Importer cannot connect to Postgres: verify `PGHOST`, `PGPORT`, `PGUSER`, `PGPASSWORD`, `PGDATABASE`, `PGSSLMODE`.
- No messages received: check `NATS_URL`, credentials, and publishing subject matches `NATS_SUBJECT`.

## Project Layout

- `cmd/main.go`: NATS subscriber and importer runner.
- `internal/config`: environment-based configuration.
- `internal/natsclient`: NATS connection setup.
- `Dockerfile`: multi-stage build, non-root runtime, docker.sock group alignment.
- `run.sh`: build/run helper with logs, status, and lifecycle commands.

## License
This project’s licensing is defined by the repository owner. If missing, treat as proprietary/private unless stated otherwise.
