# -------------------------
# Stage 1: Build
# -------------------------
FROM golang:1.25-alpine AS builder

# Install git and ca-certificates for dependency downloads
RUN apk add --no-cache git ca-certificates tzdata

WORKDIR /build

# Copy go mod files first for caching
COPY go.mod go.sum ./
RUN go mod download

# Copy source code
COPY . .

# Build static binary
RUN CGO_ENABLED=0 GOOS=linux GOARCH=amd64 go build \
    -ldflags="-s -w" \
    -o gtfs-loader \
    ./cmd/main.go

# -------------------------
# Stage 2: Runtime
# -------------------------
FROM alpine:3.20

# Install runtime deps: docker CLI + shadow tools (for group management)
RUN apk add --no-cache \
    ca-certificates \
    tzdata \
    docker-cli \
    shadow \
    && rm -rf /var/cache/apk/*

# Create non-root user (will run the app eventually)
RUN addgroup -g 1001 -S appgroup && \
    adduser -u 1001 -S appuser -G appgroup

WORKDIR /app
COPY --from=builder /build/gtfs-loader .

# Prepare tmp dir
RUN mkdir -p /app/gtfs-tmp && chown -R appuser:appgroup /app

# --------------------------------------
# Wrapper entrypoint: align docker.sock GID
# --------------------------------------
COPY <<'SH' /usr/local/bin/with-docker-sock
#!/bin/sh
set -e
SOCK=/var/run/docker.sock

RUN_USER="appuser"
RUN_SHELL="/bin/sh"

# If socket exists, sync its GID into container and add user to that group
if [ -S "$SOCK" ]; then
  GID="$(stat -c %g "$SOCK" 2>/dev/null || stat -f %g "$SOCK")"

  if ! getent group "$GID" >/dev/null 2>&1; then
    addgroup -g "$GID" -S docker || true
  fi

  GRP="$(getent group "$GID" | cut -d: -f1 || echo docker)"
  addgroup "$RUN_USER" "$GRP" 2>/dev/null || true
fi

# Exec as appuser
exec su -s "$RUN_SHELL" -c "$*" "$RUN_USER"
SH
RUN chmod +x /usr/local/bin/with-docker-sock

# Healthcheck
HEALTHCHECK --interval=30s --timeout=3s --start-period=5s --retries=3 \
    CMD pgrep gtfs-loader || exit 1

# Entrypoint wrapper drops privileges & handles docker.sock access
ENTRYPOINT ["/usr/local/bin/with-docker-sock"]
CMD ["./gtfs-loader"]