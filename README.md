# nix-quadlet-stacks

Home Manager modules for Podman container stacks using [quadlet-nix](https://github.com/SEIAROTg/quadlet-nix).

This repository contains reusable rootless Podman container stack definitions organized as Home Manager modules. Each stack is encapsulated in its own directory within `quadlet-stacks/`.

See the [nix-platform README](../README.md) for how this fits into the overall system.

---

## Repository Role & Relationships

- **Depends on**:
  - `nixpkgs` (stable NixOS 25.11 channel).
  - [quadlet-nix](https://github.com/SEIAROTg/quadlet-nix) (provides the core Home Manager quadlet generator).
- **Depended on by**:
  - [nix-system-config](../nix-system-config/README.md) consumes this repository as a flake input (`nix-quadlet-stacks`), importing `stackModules.default` to configure container services on target hosts.

---

## Directory Structure

```text
nix-quadlet-stacks/
├── flake.nix                  # Exports stackModules.default
├── lib/
│   └── default.nix            # Common helper functions
└── quadlet-stacks/            # Stack modules
    ├── default.nix            # Core module importing stack-*.nix and all stacks
    ├── stack-common.nix       # Global config options (directories, shared URLs)
    ├── stack-defaults.nix     # Boilerplate settings (restart, networks, TZ, meta schema)
    ├── stack-files.nix        # Declarative config-file copy support (stack-files option)
    ├── stack-secrets.nix      # Podman secrets mapping (stack-secrets option)
    ├── stack-sockets.nix      # Systemd user sockets (stack-sockets option)
    ├── template/              # Boilerplate reference module
    │   ├── default.nix
    │   └── oidc.nix
    ├── <stack-name>/          # Active stack modules (immich, forgejo, etc.)
    └── ...
```

---

## Unified Metadata Architecture (`options.meta`)

All quadlet stacks share a standardized metadata schema declared via `stack-defaults.nix`. This metadata drives unified integrations across the platform:

```nix
options.meta = {
  displayName = mkOption { type = types.str; description = "Human-friendly service title."; };
  description = mkOption { type = types.str; description = "Short service summary."; };
  group       = mkOption { type = types.str; description = "Logical category (e.g. Media, Network, Observability)."; };
  icon        = mkOption { type = types.str; description = "Dashboard icon slug/name."; };
  externalHost = mkOption { type = types.nullOr types.str; description = "Explicit external routing FQDN."; };
};
```

This ensures that dashboard cards (Homepage/Glance), monitoring targets (Gatus), ingress routing (Traefik), and metrics collection remain consistently named and classified across the cluster.

---

## Available Stacks

| Stack Name | Module Path | Description |
| :--- | :--- | :--- |
| **Alertmanager** | `alertmanager` | Handles and routes alerts |
| **Alloy** | `alloy` | Collects, processes, and routes telemetry data |
| **Authelia** | `authelia` | Provides Single Sign-On and user authentication |
| **Blocky** | `blocky` | Proxies DNS requests and blocks ads |
| **CrowdSec** | `crowdsec` | Provides collaborative threat prevention and IP blocking |
| **Docker Socket Proxy** | `docker-socket-proxy` | Secures and proxies Docker socket access |
| **Forgejo** | `forgejo` | Hosts Git repositories |
| **FRP Client** | `frpc` | Fast reverse proxy client to expose internal services |
| **FRP Server** | `frps` | Fast reverse proxy server |
| **Gatus** | `gatus` | Monitors service health and uptime dynamically |
| **Grafana** | `grafana` | Visualizes metrics, logs, and traces interactively |
| **Headscale** | `headscale` | Self-hosted, open-source Tailscale control server |
| **Home Assistant** | `homeassistant` | Controls and automates smart home devices |
| **Homepage** | `homepage` | Hosts a customizable application dashboard |
| **Immich** | `immich` | Manages, organizes, and backs up photos |
| **Jellyfin** | `jellyfin` | Media system for managing and streaming movies, shows, and music |
| **LLDAP** | `lldap` | Provides lightweight LDAP user directory services |
| **Loki** | `loki` | Aggregates and queries system application logs |
| **Maddy** | `maddy` | All-in-one composable mail server |
| **n8n** | `n8n` | Automates workflows using a visual editor |
| **Navidrome** | `navidrome` | Streams music from your personal audio collection |
| **Ntfy** | `ntfy` | Sends push notifications to mobile and web |
| **OpenObserve** | `openobserve` | Stores, visualizes and analyzes telemetry data |
| **OTel Collector** | `otelcol-contrib` | Collects and routes telemetry data |
| **Pangolin** | `pangolin` | Secure identity-based remote access powered by WireGuard |
| **Pangolin CLI** | `pangolin-cli` | CLI management utility for Pangolin |
| **Pangolin Newt** | `pangolin-newt` | Lightweight client-side agent for Pangolin |
| **Paperless** | `paperless` | Archives and indexes digital documents |
| **Podman Exporter** | `podman-exporter` | Exports Podman container metrics |
| **Prometheus** | `prometheus` | Collects and stores time-series monitoring metrics |
| **Test** | `test` | Multi-baseimage integration test suite |
| **Traefik** | `traefik` | Routes and load-balances HTTP networking traffic |
| **Vaultwarden** | `vaultwarden` | Manages and secures user passwords |
| **WireGuard** | `wireguard` | Fast, modern WireGuard VPN server container |

## Usage

These modules are intended to be imported via `nix-system-config` or any configuration using Home Manager. 

For a detailed explanation of common configurations, directory permissions, native secrets handling, config file generation, and OIDC support, see the [Template Module README](quadlet-stacks/template/README.md).
