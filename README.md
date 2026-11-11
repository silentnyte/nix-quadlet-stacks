# nix-quadlet-stacks

Reusable rootless Podman container stack definitions using [quadlet-nix](https://github.com/SEIAROTg/quadlet-nix) within the `nix-platform` ecosystem. Stacks are packaged as Home Manager modules under the `hmStacks.*` namespace.

See the [nix-platform README](../README.md) for overall architecture and [.agents/rules/container-permissions.md](../.agents/rules/container-permissions.md) for container user-namespace rules.

---

## Repository Role & Relationships

- **Depends on**:
  - `nixpkgs` (stable NixOS 25.11 channel).
  - [quadlet-nix](https://github.com/SEIAROTg/quadlet-nix) (Home Manager quadlet generator).
- **Depended on by**:
  - [nix-system-config](../nix-system-config/README.md) imports this repository as a flake input (`inputs.nix-quadlet-stacks.stackModules.default`), enabling stacks on target hosts via `stacks-<user>.nix`.

---

## Architecture & Framework Modules

Container definitions are enriched by a core framework located in `quadlet-stacks/`:

```text
quadlet-stacks/
├── default.nix            # Explicit static imports manifest
├── stack-common.nix       # Global paths (stacksDataDir, stacksMediaDir)
├── stack-defaults.nix     # Universal defaults (systemd restart limits, networks, timezone, meta schema)
├── stack-files.nix        # Declarative configuration file staging (stack-files option)
├── stack-secrets.nix      # Native Podman secrets binding from SOPS paths (stack-secrets option)
├── stack-sockets.nix      # Systemd user socket activation support
└── template/              # Reference implementation scaffold (default.nix, oidc.nix)
```

### Standard Stack Extensions
Cross-cutting concerns are factored into reusable container extension attributes:
- **`traefik-ext`**: Automatic reverse-proxy routing, TLS certificates, middleware chains, and entrypoint binding.
- **`homepage-ext`**: Dynamic card registration in the central Homepage dashboard.
- **`gatus-ext`**: Automated HTTP/TCP uptime and health check probe definition.
- **`authelia-ext`**: Forward-authentication middleware and OIDC client provisioning.
- **`alloy-ext`**: Standardized container log scraping and metrics forwarding.
- **`backup-ext`**: Native in-container database dumps and backup staging.
- **`socket-proxy-ext`**: Least-privilege Podman socket proxy attachment.

### 4-Tier Provisioning & Configuration Architecture
Stacks follow a strict 4-tier hierarchy for configuration and state bootstrapping:
1. **Tier 1: Native Declarative Mounts (Preferred)**: Volume mounts or `stack-files` (default mode `0640`) using `pkgs.formats.<fmt>`. Modules standardize on the two-option contract (`settings` attribute set + `settingsFile` path).
2. **Tier 2: Pre-Start Host Provisioning**: `serviceConfig.ExecStartPre` scripts (`pkgs.writeShellApplication`) for seeding missing skeleton files (e.g. Home Assistant split packages) without overwriting user data.
3. **Tier 3: Post-Start In-Container Execution**: `serviceConfig.ExecStartPost` via `podman exec` with readiness/health-check retry loops for initial admin setup (e.g. Forgejo).
4. **Tier 4: Dedicated One-Shot Companion Containers**: Dedicated `Type = "oneshot"` containers for services requiring REST API bootstrapping via network tokens.

For complete framework details, permission archetypes, and OIDC recipes, see the [Template Stack README](quadlet-stacks/template/README.md).

---

## Available Stacks

| Stack Name | Module Path | Purpose & Description |
| :--- | :--- | :--- |
| **Actual Budget** | `actualbudget` | Local-first personal finance and envelope budgeting system. |
| **Alertmanager** | `alertmanager` | Alert routing, deduplication, and notification dispatcher. |
| **Alloy** | `alloy` | Telemetry collector for logs, traces, and Prometheus metrics. |
| **Authelia** | `authelia` | Identity provider, Single Sign-On (SSO), and 2FA authentication server. |
| **Blocky** | `blocky` | Fast DNS proxy with ad-blocking and custom domain resolution. |
| **CrowdSec** | `crowdsec` | Collaborative intrusion detection and IP reputation bouncer. |
| **Dynacat** | `dynacat` | Dynamic internal DNS record and service catalog updater. |
| **Forgejo** | `forgejo` | Self-hosted lightweight Git repository hosting service. |
| **Gatus** | `gatus` | Automated service health and uptime monitoring dashboard. |
| **Grafana** | `grafana` | Interactive visualization platform for metrics, logs, and telemetry. |
| **Headscale** | `headscale` | Self-hosted, open-source Tailscale control plane server. |
| **Home Assistant** | `homeassistant` | Smart home automation controller and IoT hub. |
| **Homepage** | `homepage` | Highly configurable application startpage and cluster dashboard. |
| **Immich** | `immich` | High-performance self-hosted photo and video management solution. |
| **Jellyfin** | `jellyfin` | Multi-user media server for streaming video, music, and live TV. |
| **LLDAP** | `lldap` | Lightweight, simplified LDAP directory server for user management. |
| **Loki** | `loki` | Horizontal-scaling, multi-tenant log aggregation engine. |
| **n8n** | `n8n` | Visual workflow automation and node-based integration platform. |
| **Ntfy** | `ntfy` | Push-notification service via simple HTTP-based pub-sub. |
| **Paperless** | `paperless` | Document management system with OCR, tagging, and indexing. |
| **Podman Exporter**| `podman-exporter` | Exports rootless container runtime metrics to Prometheus. |
| **Prometheus** | `prometheus` | Time-series database and alerting monitoring system. |
| **Socket Proxy** | `socket-proxy` | Security firewall proxy restricting Podman/Docker API socket endpoints. |
| **Syncstorage-rs** | `syncstorage-rs` | Rust implementation of the Mozilla Firefox Sync server. |
| **Traefik** | `traefik` | Cloud-native edge HTTP reverse proxy and ingress load balancer. |
| **Vaultwarden** | `vaultwarden` | Lightweight Bitwarden-compatible password manager server. |

### Dormant & Retired Stacks
- `frpc` / `frps`: Fast Reverse Proxy client/server (retired in favor of WireGuard/Tailscale).
- `maddy`: All-in-one composable mail server.
- `navidrome`: Subsonic-compatible music streaming server.
- `openobserve`: Cloud-native observability platform.
- `otelcol-contrib`: OpenTelemetry collector distribution.
- `pangolin` / `pangolin-cli` / `pangolin-newt`: Identity-based overlay network tunnel.
- `wireguard`: Containerized WireGuard VPN (replaced by host-native WireGuard/Headscale).
- `test`: Container testing harness.

---

## Usage

Stacks are declared and enabled on a host within `nix-system-config/systems/<host>/stacks-<user>.nix`:

```nix
{
  hmStacks.vaultwarden = {
    enable       = true;
    imageVersion = "1.33.2";
    adminToken   = config.sops.secrets."vaultwarden/admin_token".path;
  };
}
```

---

## Documentation Policy

Individual stack `README.md` files are generated automatically. **Never manually edit stack READMEs**. Run the documenter tool when adding or modifying options:
```fish
python3 /persist/storage/nix-platform/.agents/skills/nix-platform-documenter/scripts/generate_readmes.py quadlet-stacks [stack_name ...]
```
For complete documentation rules, see [.agents/rules/documentation.md](../.agents/rules/documentation.md).
