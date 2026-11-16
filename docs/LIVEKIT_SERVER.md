# LiveKit server (Maya Live) — setup and operations

This is the production LiveKit server for the Maya Live app. It covers how it is
wired, which ports it needs, why it runs the way it does, how to deploy, check,
roll back and troubleshoot it.

## 1. Architecture

| Part | Host | What it does |
|---|---|---|
| Maya Live backend (Go) | `84.46.242.221`, `/home/mayalive/apps/maya_live` | Creates rooms and issues LiveKit tokens to the app. Reads the LiveKit URL, API key and secret from the DB table `system_streaming_engine` (admin panel → Streaming Engine). Env values are only the fallback. |
| LiveKit server (this repo) | `213.199.39.3`, `/home/livestreamingengine/apps/streamingengine` | WebRTC SFU: carries the audio and video of every live. |
| App (Flutter, livekit_client) | phones | Gets a token from the backend, then connects to `ws://213.199.39.3:7880`. |

The API key/secret in `system_streaming_engine` must match `keys:` in
`livekit.yaml` (or `LIVEKIT_KEYS` in `.env`). A mismatch shows as `401`/invalid
token in the LiveKit log.

## 2. Ports and firewall

LiveKit runs with `network_mode: host`, so it binds these directly on the server.

| Port | Proto | Use |
|---|---|---|
| 7880 | TCP | Signal (WebSocket) and REST API (backend → LiveKit) |
| 7881 | TCP | ICE over TCP: media fallback when UDP is blocked |
| 7882 | UDP | All WebRTC media, one shared port (`rtc.udp_port`) |
| 3478 | UDP | Built-in TURN server (clients behind strict mobile NAT) |
| 30000–40000 | UDP | TURN relay ports (LiveKit default; opened by LiveKit as needed) |
| 6789 | TCP | Prometheus metrics; basic auth when `LIVEKIT_METRICS_PASSWORD` is set |
| 9100 | TCP | node-exporter (host metrics); basic auth when the password is set |

The server firewall currently accepts everything (`iptables` INPUT policy
ACCEPT, no ufw). If a firewall is added later, allow at least 7880/tcp,
7881/tcp, 7882/udp, 3478/udp and 30000–40000/udp.

## 3. Why host network + one UDP port + TURN (incident 2026-11-13)

Lives kept dropping and failing to start, mostly on mobile data. Over 6 hours,
the LiveKit log showed these reasons for participants leaving:

| Reason | Count | Meaning |
|---|---|---|
| `DUPLICATE_IDENTITY` | 66 | The app joined again with the same user id while the old connection was still alive, so LiveKit closed the old one. |
| `JOIN_TIMEOUT` | 14 | The signal connected, but media never came up. |
| `RR_SUBSCRIBER_FAILED` / `RR_PUBLISHER_FAILED` | 13 / 10 | The media connection failed after connecting. |
| `PEER_CONNECTION_DISCONNECTED` | 8 | Media dropped (6 of 8 on cellular). |

Typical sequence: ICE connected in about 1s, then `connect timeout after ICE
connected` (10s). The app gave up and rejoined, which produced
`DUPLICATE_IDENTITY`. A connection that did come up failed again after 15–80s.

Causes in the old setup:

1. **Only 21 UDP ports** (`port_range_start: 50000`, `port_range_end: 50020`).
   Each person in a live uses about 2 peer connections and each takes one
   port, so about 10 people across all lives filled the server.
2. **Docker bridge network.** All UDP media went through Docker's port
   mapping. LiveKit recommends host networking for this reason.
3. **No TURN.** Users behind carrier NAT had only TCP 7881 as a fallback.

The fix (applied 2026-11-13 19:44 UTC):

- `network_mode: host` for the `livekit` service, with no `ports:` list.
- `rtc.udp_port: 7882`: one muxed UDP port for every participant. There is no
  per-connection port limit any more.
- `turn: enabled: true, udp_port: 3478`.
- `logging.level: info` (debug was too noisy for production).
- `.env`: `LIVEKIT_RTC_PORT_RANGE_START/END` commented out (see section 5).

The app side was changed at the same time (maya_live_app): client connect
timeouts went from 10s to 20s, the app auto-retries with backoff, and it
only shows a Retry button instead of raw errors.

## 4. `livekit.yaml` reference

```yaml
port: 7880
bind_addresses: ["0.0.0.0"]
rtc:
  tcp_port: 7881
  udp_port: 7882          # one UDP port for all media; do not add port_range_*
  use_external_ip: false # public IP comes from NODE_IP in .env, never hardcoded
  congestion_control:     # per-viewer layer by bandwidth (180p..720p)
    enabled: true
    allow_pause: true     # too weak for any video: pause video, keep audio
# keys: none in git; LIVEKIT_KEYS in .env must match the backend admin panel
logging:
  level: info
prometheus:
  port: 6789              # basic auth added by metrics-auth when a password is set
turn:
  enabled: true
  udp_port: 3478
```

The `metrics-auth` service in `docker-compose.yml` copies this file into the
`metrics-config` volume on every `up`, adds the metrics login if
`LIVEKIT_METRICS_PASSWORD` is set, and LiveKit reads it from
`/etc/lk/livekit.yaml`.

## 5. `.env` variables (server only, never committed)

| Variable | Effect |
|---|---|
| `NODE_IP` | **Required.** Public IP advertised to clients (ICE). `docker compose up` refuses to start without it. A wrong IP gives "media connection timed out (ICE)" in the app. |
| `LIVEKIT_KEYS` | **Required.** `key: secret`. Not stored in `livekit.yaml`. |
| `UDP_PORT`, `LIVEKIT_TURN_UDP_PORT` | Override `rtc.udp_port` (7882) / `turn.udp_port` (3478). |
| `LIVEKIT_LOGGING_LEVEL` | `debug`/`info`/`warn`/`error`. Overrides `logging.level`. |
| any `LIVEKIT_<yaml_path>` | Overrides that `livekit.yaml` key, e.g. `LIVEKIT_RTC_TCP_PORT` for `rtc.tcp_port`. |
| `LIVEKIT_PORT`, `LIVEKIT_RTC_TCP_PORT` | Override `port` / `rtc.tcp_port` (keep 7880 / 7881). |
| `LIVEKIT_METRICS_USER`, `LIVEKIT_METRICS_PASSWORD` | Metrics login for 6789 and 9100. |
| `LIVEKIT_RTC_PORT_RANGE_START/END` | **Must not be set.** Every `LIVEKIT_*` variable overrides `livekit.yaml`, and a port range takes priority over `rtc.udp_port`. With them set, LiveKit silently goes back to the 21-port range. |

## 6. Deploy

On the LiveKit server (213.199.39.3):

```bash
cd /home/livestreamingengine/apps/streamingengine
sudo -u livestreamingengine git pull
docker compose up -d
```

`up -d` rebuilds/recreates only what changed. A LiveKit restart drops lives that
are running at that moment (the app reconnects by itself), so deploy when few
people are live.

### Auto-deploy

The server checks `origin/main` every 2 minutes (systemd timer
`livekit-autodeploy.timer`, script `deploy/autodeploy.sh`). On new commits it
fast-forwards the checkout and runs `docker compose up -d --build`. The Go
build uses BuildKit cache mounts, so only changed packages recompile. Pushes
that touch only docs/markdown/.github fast-forward without a restart. Hand
edits on the server are stashed first (`git stash list`), never lost.

A push that changes `livekit.yaml`, `docker-compose.yml` or the code recreates
`livekit-engine`, which drops running lives for a few seconds. Push those when
few people are live.

Install once (as root on the server):

```bash
sudo sh /home/streamingengine/apps/streamingengine/deploy/install-autodeploy.sh
```

The installer writes the systemd unit for the folder it lives in and the
user that owns it, so it works whatever the server user is called. Run it
again after moving the checkout. Remove with `... install-autodeploy.sh uninstall`.

Status and history:

```bash
systemctl list-timers livekit-autodeploy.timer
journalctl -u livekit-autodeploy --since today
```

Pause it: `systemctl stop livekit-autodeploy.timer` (`start` to resume).

## 7. Verify after a deploy

```bash
docker compose ps                         # livekit-engine Up (healthy)
docker inspect -f '{{.HostConfig.NetworkMode}}' livekit-engine   # host
docker compose logs --tail 50 livekit     # "Starting TURN server" ... portUDP 3478,
                                          # "starting LiveKit server" ... rtc.portUDP Start 7882
ss -lunp | grep -E '7882|3478'            # livekit-server on both
```

From another machine:

```bash
curl -s -o /dev/null -w '%{http_code}\n' http://213.199.39.3:7880   # 200
nc -vz 213.199.39.3 7881
```

In the admin panel, Streaming Engine → Test should succeed. Then start a live
on a phone on mobile data and join it from a second phone.

## 8. Troubleshooting

Read the reasons participants left:

```bash
docker logs --since 1h livekit-engine 2>&1 | grep -o '"reason": "[A-Z_]*"' | sort | uniq -c | sort -rn
```

| Reason | Usual cause |
|---|---|
| `CLIENT_REQUEST_LEAVE` | Normal leave from the app. |
| `SERVICE_REQUEST_DELETE_ROOM` | Backend closed the room (host ended or left). |
| `DUPLICATE_IDENTITY` | Same user joined twice (app rejoin while still connected). A few are normal after network changes; many means media does not come up. |
| `JOIN_TIMEOUT`, `RR_*_FAILED`, `PEER_CONNECTION_DISCONNECTED` | Media path problem: check UDP 7882/3478 are listening, the firewall, and that no `LIVEKIT_RTC_PORT_RANGE_*` is set. |
| `401` / invalid token | Key/secret in `system_streaming_engine` does not match LiveKit. |

Which connection type clients use:

```bash
docker logs --since 1h livekit-engine 2>&1 | grep -o '\[selected:1\]\[trickle\] [a-z0-9]* [a-z]*' | sort | uniq -c
```

## 9. Optional tuning

LiveKit warns at start that the UDP receive buffer is small (425984, suggested
5000000). To raise it:

```bash
sysctl -w net.core.rmem_max=5000000 net.core.wmem_max=5000000
printf 'net.core.rmem_max=5000000\nnet.core.wmem_max=5000000\n' > /etc/sysctl.d/90-livekit.conf
docker compose up -d --force-recreate livekit
```

## 10. Rollback

The files from before the 2026-11-13 change are on the server in
`backup_20261113_194322/` (docker-compose.yml, livekit.yaml, .env):

```bash
cd /home/livestreamingengine/apps/streamingengine
cp -p backup_20261113_194322/docker-compose.yml backup_20261113_194322/livekit.yaml .
cp -p backup_20261113_194322/.env .
docker compose up -d
```

## 11. Next step (not done yet): TURN over TLS on 443

The strictest mobile and office networks only allow TCP 443. For those, give
the server a domain (for example `turn.example.com` → 213.199.39.3), get a
certificate, and add to `livekit.yaml`:

```yaml
turn:
  enabled: true
  domain: turn.example.com
  tls_port: 443
  udp_port: 3478
  cert_file: /path/fullchain.pem
  key_file: /path/privkey.pem
```

Port 443 must be free on the host for this.
