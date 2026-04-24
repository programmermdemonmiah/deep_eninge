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
1. **Base Image Context (`Dockerfile`)**: It uses a multistage build (`golang:1.25-alpine`) to compile the binary, then dumps the binary directly into a slim distroless container. This prevents OS bloat.
2. **Restart Policy**: Bound with `--restart always`. If the server loses power, Docker auto-revives the stream on boot.

### How to Simulate the Docker Running System Locally
To emulate the exact Linux environment that your Contabo production server utilizes:

1. **Construct Image Stack:** Build the standard GHCR-compatible image directly into Docker daemon:
   ```bash
   docker build -t livekit-engine-local .
   ```
   
2. **Execute Full Environment Map:**
   Boot the container and map the WebRTC Networking Ports (`7880-7882`, `50000-50020`) safely out to the internet, and inject `livekit.yaml` seamlessly through Docker volumes (`-v`).
   
   ```bash
   docker run --rm -d \
     --name livekit-engine \
     -p 7880:7880 \
     -p 7881:7881 \
     -p 7882:7882/udp \
     -p 50000-50020:50000-50020/udp \
     -v $(pwd)/livekit.yaml:/livekit.yaml \
     livekit-engine-local \
     --config /livekit.yaml
   ```

3. **Check Runtime Health:** Read the logs in real-time.
   ```bash
   docker logs -f livekit-engine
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
