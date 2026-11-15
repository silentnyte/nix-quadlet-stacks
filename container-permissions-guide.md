# Container Permissions Guide for Nix Quadlet Stacks

For the canonical UID/GID, `userns`, and volume (`:rw,U`) rules, see [.agents/rules/container-permissions.md](../.agents/rules/container-permissions.md).

By default, rootless Podman maps container UID `0` directly to host UID `1000` (`0 -> 1000`), so **leave `userns` unset** unless the image enforces non-root execution (in which case set **both** `userns = "keep-id";` and `user = "1000:100";`, or `:rw,U` on internal DB/cache mounts in `keep-id` pods).

## Inspecting a Bare Container Image

1. **Check the default image user**:
   ```fish
   podman image inspect <image-name>:<tag> | jq '.[0].Config.User'
   ```
   - `""`, `"root"`, or `"0"`: Starts as root — leave `userns` unset (including LinuxServer.io / `s6-overlay` images, which require UID `0` to drop privileges via `PUID`/`PGID`).
   - Specific UID (e.g. `"472"` for Grafana, `"10001"` for Loki): Enforces non-root — set `userns = "keep-id";` and `user = "1000:100";`.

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
