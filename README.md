# 🚀 High-Performance LiveKit Streaming Engine

## 📖 System Overview

This repository contains the completely customized **LiveKit Server Engine**. The engine acts as the core WebRTC backend to handle real-time scalable, low-latency audio/video live-streaming, chat messaging, and emoji animations for client frontend apps. It can be run natively, compiled as a binary, run in Docker, or automatically deployed to a VPS.

---

## 🔑 1. API Keys & App Secrets (Authentication)

LiveKit relies strictly on an API Key and Secret matching pairing to authenticate any client (React, Flutter) or backend app attempting to connect.

### How to Get Your API Key & Secret
To generate cryptographically secure keys, you must use the official LiveKit CLI tool:
1. **Install CLI:** Open a terminal and run `curl -sSL https://get.livekit.io/cli | bash` (Mac/Linux)
2. **Generate Keypair:** Run the command:
   ```bash
   livekit-cli create-keys
   ```
3. **Copy Output:** It will output a random pair exactly like this:
   ```
   API Key: APIcLPShdtsfCR9
   API Secret: p7Lf5xQddkm2n0edpDBQTHfAaAge9yBgHFK1cMgsmaeB
   ```

### Which File to Find and Put Them In
You must inject these keys directly into the `livekit.yaml` file located in the root of this repository. Open the file and trace down to the `keys:` block. It must look exactly like this format:

```yaml
# livekit.yaml
keys:
  APIcLPShdtsfCR9: p7Lf5xQddkm2n0edpDBQTHfAaAge9yBgHFK1cMgsmaeB
```

*Note: Your Frontend/Backend applications must also contain these exact same keys (usually as `.env` variables) in order to securely sign JWT Tokens.*

---

## ⚙️ 2. Configuration & External Data (`livekit.yaml`) 

The server receives **all runtime data, network logic, and environment states** directly from the `livekit.yaml` file.

#### General System Configuration
```yaml
port: 7880                 # Standard API / Signaling Port over HTTP
development: false         # Locks the environment in Server Production Mode
bind_addresses:
  - "0.0.0.0"              # Bares the web-server openly to the network interface
```

#### Real-Time Communication (RTC) Rules
Video and audio require strict WebRTC networking pipelines.
```yaml
rtc:
  tcp_port: 7881           # TCP Fallback if users are behind restrictive firewalls
  port_range_start: 50000  # Start UDP Range Allocation 
  port_range_end: 50020    # End UDP Range Allocation
  use_external_ip: false   # Disables standard auto-IP detection to enforce manual IP
  node_ip: 144.91.115.71   # Your core routing table Contabo Public Server ID
```

#### Logging
```yaml
logging:
  level: debug # Supported strings: debug, info, warn, error
```

---

## 🏃‍♂️ 3. Native Local Running System (Go Developer Mode)

If you are developing core engine features inside the Go codebase, you can run the server natively without compiling a final build or touching Docker.

1. **Pull Dependencies:** Download all Go modules associated with the core.
   ```bash
   go mod download
   ```
2. **Setup Check:** Adjust `livekit.yaml` changing `development: false` to `development: true` for debugging output. 
3. **Execute Server Natively:** Run the pure uncompiled code in developer space:
   ```bash
   go run ./cmd/server --config livekit.yaml
   ```

---

## 🛠️ 4. Build Running System (Compiled Go Binary)

When you are ready to test the compiled physical executable artifact natively on your Linux/Mac environment.

1. **Compile Machine Binary:**
   ```bash
   go build -o livekit-server ./cmd/server
   ```
2. **Execute Binary File:** The compiler has produced `livekit-server`. Run it alongside the YAML payload:
   ```bash
   ./livekit-server --config livekit.yaml
   ```

---

## 🐳 5. Docker Full System & Container Anatomy

The custom deployment runs exclusively inside a Docker Container environment isolating the Golang service from the physical server OS.

### Docker Container Anatomy
1. **Base Image Context (`Dockerfile`)**: It uses a clean multi-stage build (`golang:1.25-alpine` -> `alpine:3.21`) to compile statically linked binaries with stripped symbols (`-ldflags "-s -w"`), resulting in an ultra-lightweight, secure image.
2. **Built-in CA Certificates & Timezone Data**: Ensures TLS/HTTPS webhooks, egress/ingress, and TURN auth operate properly.
3. **Port Map & Exposure**:
   - `7880/tcp`: HTTP Signaling, Room Management REST API, and WHIP/WHEP ingress.
   - `7881/tcp`: WebRTC ICE fallback over TCP (for users behind restricted corporate firewalls).
   - `7882/udp`: WebRTC TURN/ICE signaling over UDP.
   - `50000-50020/udp`: High-throughput WebRTC media packet distribution (configured in `livekit.yaml`).
4. **Health Check**: Native container health check validates LiveKit's `/` endpoint every 15s.

---

### Option A: Run via Docker Compose (Recommended)

1. **Start LiveKit Engine**:
   ```bash
   docker compose up -d
   ```

2. **Check Logs**:
   ```bash
   docker compose logs -f
   ```

3. **Check Container Health Status**:
   ```bash
   docker compose ps
   ```

4. **Stop Container**:
   ```bash
   docker compose down
   ```

#### Distributed Mode with Redis (Optional Cluster Setup):
To run LiveKit alongside a dedicated Redis instance for multi-node room synchronization:
```bash
docker compose -f docker-compose.cluster.yml up -d
```

---

### Option B: Run via Standard Docker CLI

1. **Construct Image Stack:**
   Build the Docker image locally:
   ```bash
   docker build -t livekit-engine-local .
   ```
   
2. **Execute Container:**
   Boot the container and map the WebRTC Networking Ports (`7880-7882`, `50000-50020`), injecting `livekit.yaml` through Docker volumes:
   
   ```bash
   docker run --rm -d \
     --name livekit-engine \
     -p 7880:7880 \
     -p 7881:7881 \
     -p 7882:7882/udp \
     -p 50000-50020:50000-50020/udp \
     -v $(pwd)/livekit.yaml:/etc/livekit.yaml:ro \
     livekit-engine-local \
     --config /etc/livekit.yaml
   ```

3. **Check Runtime Health & Logs:**
   ```bash
   docker logs -f livekit-engine
   ```

4. **Verify Health Endpoint:**
   ```bash
   curl -I http://localhost:7880/
   ```

---

## 🚢 6. Full CI/CD Deployment Architecture (Production)

The core deployment relies on a GitHub Actions autonomous infrastructure (`.github/workflows/docker.yaml`). You do not manual SSH to update code!

### Phase A: GitHub Actions Pipeline
1. **Trigger Engine**: Pushing code via `git push origin main` triggers the CI runner pipeline.
2. **Code Generation**: The cloud spins up an `ubuntu-latest` worker, runs `go mod download`, and dynamically constructs templates using `mage generate`.
3. **Multi-Arch Docker Build & GHCR Cache**: GitHub utilizes `docker/build-push-action` to compile your Golang framework to simultaneously support hardware (`linux/amd64` and `linux/arm64`). It pushes this packaged image dynamically tagged securely into **GitHub Container Registry (GHCR)**.

### Phase B: VPS Deployment Mapping (Appleboy SSH)
1. **Extrusion Start**: The Action injects its SSH Secret strings and successfully authenticates into your Contabo Ubuntu Server (`vmi3227933`).
2. **Registry Login**: Your VPS runs a Personal Access Token (`GHCR_TOKEN`) to establish trust with GitHub's Docker image vault.
3. **Update Sequence & Swap**: 
   - It pulls down the newest `latest` image tag containing your changes.
   - It forcefully stops (`docker stop livekit-engine`) and removes the active instance.
4. **Data Sync**: The runner base64-encodes your newest `livekit.yaml` contents, transfers over network arrays, and reconstructs the pristine config file locally in `/home/livekit_engine/livekit.yaml`.
5. **Wakeup & Port Restructure**: Docker fires up the LiveKit container permanently attached to the new codebase.
# livekit_engine

## 📊 7. Server Monitor metrics (Maya Live admin panel)

The Maya Live admin page **Server Monitor → LiveKit Engine** reads rooms and
participants from the LiveKit API. For the LiveKit host's CPU, memory, load,
network and media bandwidth it scrapes two Prometheus endpoints on this server:

| Port | Exporter | What |
|---|---|---|
| 6789 | LiveKit (`prometheus.port` in `livekit.yaml`) | rooms, participants, tracks, media bytes in/out, LiveKit process CPU/RAM |
| 9100 | `node-exporter` service in `docker-compose.yml` | host CPU, memory, load, disk, network |

Both listen on **127.0.0.1 only** by default. Never open them to the internet:
only the backend server may reach them.

### Deploy steps

Production is deployed by `.github/workflows/docker.yaml` on every push to
`main` (it uploads `livekit.yaml` and runs `docker run` for `livekit-engine`
and `livekit-node-exporter`). `docker-compose.yml` has the same services for
compose-based installs.

1. GitHub → this repo → Settings → Secrets and variables → Actions →
   **Secrets**: `METRICS_USER` (e.g. `monitor`) and `METRICS_PASSWORD`
   (a long random string of letters/digits, e.g. `openssl rand -hex 24`).
   With `METRICS_PASSWORD` set, the deploy turns on basic auth for both
   exporters (LiveKit `prometheus.username/password`, node-exporter
   `--web.config.file` with a bcrypt hash) and only then listens on all
   interfaces. Without it both stay on 127.0.0.1.
2. Recommended in addition, on the LiveKit server (`BACKEND_IP` = the backend
   VPS's public IP):

   ```bash
   sudo ufw allow from BACKEND_IP to any port 9100 proto tcp
   sudo ufw deny 9100/tcp
   # 6789 is published by Docker, which bypasses ufw:
   sudo iptables -I DOCKER-USER -p tcp --dport 6789 ! -s BACKEND_IP -j DROP
   sudo apt-get install -y iptables-persistent && sudo netfilter-persistent save
   ```

3. Re-run the "docker" workflow (Actions → Run workflow) when no one is live:
   the deploy restarts LiveKit.
4. On the backend server's `.env`: `LIVEKIT_METRICS_USER` /
   `LIVEKIT_METRICS_PASSWORD` = the same values, then recreate the backend
   container. The admin Server Monitor scrapes `http://<LiveKit host>:6789`
   and `:9100` by default, so no URL has to be typed.

Optional overrides (repo **Variables**): `LIVEKIT_METRICS_BIND`,
`NODE_EXPORTER_LISTEN`.

Check: from the backend server `curl -s http://LIVEKIT_IP:6789/metrics | head`
and `curl -s http://LIVEKIT_IP:9100/metrics | head` answer; from any other
machine both time out.


### Admin panel

Streaming Engine → **Server Monitor: LiveKit host metrics**:

- LiveKit metrics URL: `http://LIVEKIT_IP:6789/metrics`
- Node exporter URL: `http://LIVEKIT_IP:9100/metrics`
