# Container Permissions Guide for Nix Quadlet Stacks

When adding a new stack to the `nix-quadlet-stacks` environment, ensuring correct file permissions between the rootless Podman containers and the host filesystem is critical. By default, our stacks use `userns = "keep-id"` to simplify this mapping.

This guide explains how to determine the correct user settings (`userns` and `user`) for a new container.

## 1. Understand the Default Configuration

Our standardized baseline for new stacks is:
```nix
containerConfig = {
  userns = "keep-id";
  user = "1000:100";
};
```
*   **`userns = "keep-id"`**: Maps the host user (e.g., UID 1000) to the *same* UID inside the container.
*   **`user = "1000:100"`**: Forces the container process to run as this specific UID/GID.

When both are used, the container process runs as your host user and can read/write to host directories (like `${dataDir}`) without any "Permission denied" errors.

## 2. How to Inspect a Bare Container Image

Before applying the baseline configuration, you must verify how the image expects to run. Some images require running as `root` (UID 0) internally to perform setup tasks before dropping privileges.

### Step A: Check the Default Image User
Run this command to see what user the image specifies in its Dockerfile:
```bash
podman image inspect <image-name>:<tag> | jq '.[0].Config.User'
```
*   **If it returns `""` or `"root"` or `"0"`**: The container expects to start as root.
*   **If it returns a specific user (e.g., `"472"` for Grafana, `"10001"` for Loki)**: The container expects to run as an unprivileged user.

### Step B: Inspect Internal Directory Ownership
If a container expects to write to an internal directory (e.g., `/etc/config` or `/usr/src/app`), check who owns that directory inside the image.

Run a temporary container, overriding the entrypoint:
```bash
# Replace /data with the path the container writes to
podman run --rm --entrypoint /bin/sh <image-name>:<tag> -c "ls -ld /data"
```
*(Note: If the image is "distroless" and lacks `/bin/sh`, you may need to use `podman mount` on a dummy container to inspect the filesystem).*

## 3. Decision Matrix: How to Configure the Stack

Based on your findings, choose one of the following approaches:

### Scenario 1: The Standard App (Most common)
**Condition**: The app writes to a host bind mount (e.g., `${dataDir}`) and does not require internal root privileges to start.
**Action**: Use the standard configuration.
```nix
userns = "keep-id";
user = "1000:100";
```

### Scenario 2: LinuxServer.io Images (e.g., Jellyfin, Radarr)
**Condition**: The image uses `s6-overlay` and the documentation explicitly uses `PUID` and `PGID` environment variables.
**Action**: Use `keep-id`, set the environment variables, but **DO NOT** set the `user` property.
```nix
userns = "keep-id";
# Do NOT set user = "1000:100"
environments = {
  PUID = "1000";
  PGID = "100";
};
```
*Why?* The `s6-overlay` init system requires internal root privileges to execute setup tasks and change supplementary groups before it uses `su-exec` to drop privileges down to your `PUID`. If you force the container to start as `1000:100`, the overlay crashes.

### Scenario 3: The "Needs Root Internally" App
**Condition**: The container MUST start as root (0) to `chown` directories, install packages, or it fails with errors like `mkdir -p failed for path /usr/src/.config: Permission denied` when forced to run as `1000:100`.
**Action**: Use `keep-id` on the pod/container, but **do not** set the `user` property.
```nix
userns = "keep-id";
# Do NOT set user = "1000:100"
```
*Why?* The container will start as root (which maps to a subuid like 100000 on the host) and successfully complete its internal setup. **Caveat**: If it needs to write to a host volume (`${dataDir}`), the host directory may need adjusted permissions (e.g., `chmod 777` or initialization via a setup container) because the subuid will not have write access to directories owned by host UID 1000.

## 4. Troubleshooting Permission Denied

If you encounter `[Errno 13] Permission denied` in the logs:

1.  **Check who is denying access**: Is it failing to write to a host path (e.g., `/data`) or an internal container path (e.g., `/usr/src/app/.cache`)?
2.  **Verify runtime user**: Check what user the container is actually running as:
    ```bash
    podman exec <container-name> id
    ```
3.  **Verify host permissions**: Check the owner of the host directory:
    ```bash
    ls -ln /home/vops/persist/nixos-pveVM/stacks/data/<stack-name>
    ```
4.  **Align them**: Ensure the UID from step 2 matches the owner from step 3. If the host is 1000 and the container is 100000 (subuid), either set `user = "1000:100"` in the Nix config, or fix the host directory permissions to allow the subuid.
