# 🚀 High-Performance LiveKit Streaming Engine

## 📖 System Overview

> **Production setup and operations:** see [docs/LIVEKIT_SERVER.md](docs/LIVEKIT_SERVER.md) (ports, host network, TURN, deploy, rollback, troubleshooting).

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
  udp_port: 7882           # One shared UDP port for all WebRTC media (no port range)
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
   - `7882/udp`: All WebRTC media over UDP (one muxed port, `rtc.udp_port`).
   - `3478/udp`: Built-in TURN server for clients behind strict mobile NAT.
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
   Boot the container and map the WebRTC Networking Ports (`7880-7882`, `3478/udp`), injecting `livekit.yaml` through Docker volumes:
   
   ```bash
   docker run --rm -d \
     --name livekit-engine \
     -p 7880:7880 \
     -p 7881:7881 \
     -p 7882:7882/udp \
     -p 3478:3478/udp \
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

## 🚢 6. Production deployment (docker compose on the server)

There is no GitHub Actions deploy any more: pushing to GitHub never restarts
LiveKit. Production runs from a clone of this repo on the LiveKit server,
`~/apps/streamingengine`, with `docker compose` and the `.env` next to it.

```bash
cd ~/apps/streamingengine
git pull
docker compose up -d --build     # restarts LiveKit: do it when no one is live
docker compose ps
docker compose logs -f livekit
```

`.env` (copy `.env.example`): `NODE_IP` (the server's public IP),
`LIVEKIT_KEYS` (`key: secret`, with the space; overrides `livekit.yaml`),
`LIVEKIT_METRICS_USER` / `LIVEKIT_METRICS_PASSWORD`.

Containers: `livekit-engine` (host network: 7880, 7881, 7882/udp,
3478/udp, 6789), `livekit-node-exporter` (host network, 9100) and the one-shot
`metrics-auth` that prepares their configs on every `up`.

### One-time move from the old `docker run` deploy

The old GitHub Actions deploy started `livekit-engine` with `docker run` from
`/home/livekit_engine`. Once, when no one is live:

```bash
docker stop livekit-engine livekit-node-exporter 2>/dev/null; docker rm livekit-engine livekit-node-exporter 2>/dev/null
cd ~/apps/streamingengine && git pull
# add any missing lines from .env.example to .env (LIVEKIT_METRICS_USER / LIVEKIT_METRICS_PASSWORD)
docker compose up -d --build
```

## 📊 7. Server Monitor metrics (Maya Live admin panel)

The Maya Live admin page **Server Monitor → Streaming Server** shows this
server's CPU, memory, disk, disk IO and network (node-exporter, port 9100)
plus LiveKit's media bandwidth and process CPU/RAM (LiveKit exporter, port
6789), next to rooms and participants from the LiveKit API.

- Set `LIVEKIT_METRICS_PASSWORD` (letters/digits, e.g. `openssl rand -hex 24`)
  and `LIVEKIT_METRICS_USER` (default `monitor`) in `.env`, then
  `docker compose up -d`. Both exporters then require that login and listen on
  all interfaces. Without a password, LiveKit metrics are off and node-exporter
  listens on 127.0.0.1 only.
- In the admin panel → **Streaming Engine** → *Server Monitor: LiveKit host
  metrics*: enter the same **Metrics username** and **Metrics password**. The
  metrics URLs default to the LiveKit URL's host on ports 6789 and 9100.
- Check on this server:

  ```bash
  curl -s -u monitor:PASSWORD http://localhost:6789/metrics | head -3
  curl -s -u monitor:PASSWORD http://localhost:9100/metrics | head -3
  curl -s -o /dev/null -w '%{http_code}\n' http://localhost:9100/metrics   # 401 without login
  ```

- Optional extra layer: only the backend server may connect
  (`BACKEND_IP` = the backend VPS's public IP):

  ```bash
  sudo ufw allow from BACKEND_IP to any port 9100 proto tcp && sudo ufw deny 9100/tcp
  sudo iptables -I DOCKER-USER -p tcp --dport 6789 ! -s BACKEND_IP -j DROP   # Docker ports skip ufw
  sudo apt-get install -y iptables-persistent && sudo netfilter-persistent save
  ```
