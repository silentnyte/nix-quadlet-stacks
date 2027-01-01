# Container Permissions Guide for Nix Quadlet Stacks

Host user UID/GID are configured via `hmStacks.common.{uid,gid}` (default `1000:100`, exposed as `stackCommon.uidGid`). All persistent host storage must be owned by that operator UID:GID.

## User Namespace Archetypes

1. **Default Rootless (`0 -> 1000`) — leave `userns` unset**:
   - **Use for**: Containers running as root internally (`traefik`, `crowdsec`, `socket-proxy`, `homeassistant`, `wireguard`, `gatus`, `ntfy`, `dynacat`, `actualbudget`, `headscale`, `alloy`) and LinuxServer.io / S6-overlay images (`jellyfin`, `lscr.io/*`).
   - Container UID `0` maps directly to host UID `1000` (files written as `1000:100`); S6-overlay requires UID `0` to drop privileges via `PUID` / `PGID` (`PUID = "0"; PGID = "0";` or defaults).

2. **Keep-ID Non-Root (`1000 -> 1000`)**:
   - **Use for**: Images enforcing non-root execution (`n8n`, `prometheus`, `grafana`, `loki`, `blocky`, `lldap`, `podman-exporter`).
   - **Must set both** `userns = "keep-id";` and `user = stackCommon.uidGid;` in `containerConfig`. Setting `keep-id` without `user = stackCommon.uidGid;` maps container root to host subuid `100000`, breaking access to host-owned paths.

3. **Keep-ID Pods with Internal Daemons (`postgres`, `valkey`, `redis`)**:
   - **Use for**: `keep-id` pods with DB/cache daemons (`authelia`, `immich`, `paperless`, `forgejo`, `syncstorage-rs`, `pangolin`).
   - Internal daemon UIDs (Postgres `70`/`999`, Valkey `999`) map to host subuids (`100069`, `100998`). Persistent DB/cache mounts **must** use `:rw,U` (or `:U`) so Podman chowns the host path to the daemon subuid:
     `"${dataDir}/db:/var/lib/postgresql:rw,U"`

4. **Env SubUID Trap**:
   - Never set `UID = "1000"` / `GID = "100"` in `environments` (e.g., CrowdSec, n8n) unless `userns = "keep-id"` is enabled; otherwise UID `1000` maps to host subuid `100099`/`165635`.

## Inspecting a Bare Container Image

1. **Check the default image user**:
   ```fish
   podman image inspect <image-name>:<tag> | jq '.[0].Config.User'
   ```
   - `""`, `"root"`, or `"0"`: Starts as root — leave `userns` unset (including LinuxServer.io / `s6-overlay` images, which require UID `0` to drop privileges via `PUID`/`PGID`).
   - Specific UID (e.g. `"472"` for Grafana, `"10001"` for Loki): Enforces non-root — set `userns = "keep-id";` and `user = stackCommon.uidGid;`.

2. **Inspect internal directory ownership**:
   ```fish
   podman run --rm --entrypoint /bin/sh <image-name>:<tag> -c "ls -ld /data"
   ```

## Troubleshooting `Permission denied`

1. **Verify runtime UID inside the container**:
   ```fish
   podman exec <container-name> id
   ```
2. **Verify host directory ownership** (under `stackCommon.stacksDataDir`, e.g. `~/stacks/data/<stack-name>`):
   ```fish
   ls -ln ~/stacks/data/<stack-name>
   ```
3. **Align UID/GID**: Ensure persistent host paths are owned by `1000:100`, or use `:rw,U` on DB/cache bind mounts inside `keep-id` pods so Podman chowns them to the daemon's mapped subuid.
4. **Automated Enforcement**: The VM integration test harness (`tests/vm/check.sh`) automatically audits host `1000:100` ownership under `~/stacks/{config,data,media}` (excluding `:U` mounts) for every stack test.
