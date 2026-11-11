# ==========================================
# Stage 1: Build LiveKit Server binary
# ==========================================
FROM golang:1.25-alpine AS builder

ARG TARGETPLATFORM
ARG TARGETARCH

RUN apk add --no-cache git

WORKDIR /workspace

# Cache Go modules layer
COPY go.mod go.sum ./
RUN go mod download

# Copy application source code
COPY cmd/ cmd/
COPY pkg/ pkg/
COPY test/ test/
COPY tools/ tools/
COPY version/ version/

# Compile statically linked binary with stripped symbols
# Uses TARGETARCH when provided (e.g. buildx multi-arch), or defaults to native Go arch
RUN if [ -n "$TARGETARCH" ]; then export GOARCH="$TARGETARCH"; fi && \
    CGO_ENABLED=0 GOOS=linux go build \
    -ldflags "-s -w" \
    -a -o /workspace/livekit-server ./cmd/server

# ==========================================
# Stage 2: Minimal & secure runtime container
# ==========================================
FROM alpine:3.21

# Install CA certificates for TLS/HTTPS webhooks/egress, timezone data, and healthcheck utilities
RUN apk add --no-cache ca-certificates tzdata wget

WORKDIR /livekit

# Copy binary from builder
COPY --from=builder /workspace/livekit-server /livekit-server
RUN ln -s /livekit-server /usr/local/bin/livekit-server

# Copy default livekit config file
COPY livekit.yaml /etc/livekit.yaml

# Expose standard LiveKit ports:
# 7880/tcp: HTTP API, WebSocket signaling & WebRTC HTTP ingress
# 7881/tcp: WebRTC over TCP (fallback for restrictive firewalls)
# 7882/udp: WebRTC over UDP / TURN signaling
# 50000-50020/udp: WebRTC UDP media port range
EXPOSE 7880 7881 7882/udp 50000-50020/udp

# Healthcheck checking the root status handler
HEALTHCHECK --interval=15s --timeout=5s --start-period=5s --retries=3 \
  CMD wget -q --spider http://127.0.0.1:7880/ || exit 1

ENTRYPOINT ["/livekit-server"]
CMD ["--config", "/etc/livekit.yaml"]
