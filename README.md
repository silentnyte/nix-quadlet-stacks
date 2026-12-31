# nix-quadlet-stacks

[![built with nix](https://img.shields.io/static/v1?logo=nixos&logoColor=white&label=&message=Built%20with%20Nix&color=41439a)](https://builtwithnix.org)
[![CI](https://github.com/silentnyte/nix-quadlet-stacks/actions/workflows/ci.yaml/badge.svg)](https://github.com/silentnyte/nix-quadlet-stacks/actions/workflows/ci.yaml)
[![Trivy](https://github.com/silentnyte/nix-quadlet-stacks/actions/workflows/trivy.yaml/badge.svg)](https://github.com/silentnyte/nix-quadlet-stacks/actions/workflows/trivy.yaml)
[![Renovate](https://img.shields.io/badge/renovate-enabled-brightgreen.svg)](https://renovatebot.com)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)

Reusable rootless Podman container stack definitions using [quadlet-nix](https://github.com/SEIAROTg/quadlet-nix) within the `nix-platform` ecosystem. Stacks are packaged as Home Manager modules under the `hmStacks.*` namespace.

See the [nix-platform README](https://github.com/silentnyte/nix-platform/blob/main/README.md) for overall architecture and [container-permissions-guide.md](container-permissions-guide.md) for container user-namespace rules.

> [!NOTE]
> Special thanks to [Tarow](https://github.com/Tarow) for the inspiration behind this repository. Check out their `services.podman`-based project in [Acknowledgments](#acknowledgments) below.

---

## Repository Role & Relationships

- **Depends on**:
    - `nixpkgs` (stable NixOS channel).
    - [quadlet-nix](https://github.com/SEIAROTg/quadlet-nix) (Home Manager quadlet generator).
- **Depended on by**:
    - [nix-systems](https://github.com/silentnyte/nix-systems/blob/main/README.md) imports this repository as a flake input (`inputs.nix-quadlet-stacks.stackModules.default`), enabling stacks on target hosts via `stacks-<user>.nix`.
    - Standalone consumers can import `inputs.nix-quadlet-stacks.homeModules.default`, which bundles `quadlet-nix.homeManagerModules.quadlet` alongside the stack modules.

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

Cross-cutting concerns are factored into reusable container extension attributes (see [ARCHITECTURE.md](ARCHITECTURE.md#b-extension-modules--extnix-contract-summary) for full contracts):

- **`traefik-ext`**: Automatic reverse-proxy routing, TLS certificates, middleware chains, and entrypoint binding.
- **`homepage-ext`**: Dynamic card registration in the central Homepage dashboard.
- **`dynacat-ext`**: Dynamic dashboard widget registration and category grouping.
- **`gatus-ext`**: Automated HTTP/TCP uptime and health check probe definition.
- **`authelia-ext`**: Forward-authentication middleware and OIDC client provisioning.
- **`alloy-ext`**: Standardized container log scraping and metrics forwarding.
- **`backup-ext`**: Native in-container database dumps and backup staging.
- **`socket-proxy-ext`**: Least-privilege Podman socket proxy attachment.

### Authoring & Provisioning

New stacks follow the **4-Tier Provisioning Architecture** (`stack-files` → `ExecStartPre` → `ExecStartPost` → `oneshot` companion) documented in [create-stack](https://github.com/silentnyte/nix-platform/blob/main/.agents/skills/create-stack/SKILL.md). For complete `meta.*`, extension, common options, and OIDC mechanics, see [ARCHITECTURE.md](ARCHITECTURE.md). For the starter scaffold, see [quadlet-stacks/template/default.nix](quadlet-stacks/template/default.nix).

---

## Usage

Enabling stacks automatically wires up cross-cutting integrations via the extension modules above:

- Routing, TLS certificates, and middleware chains in **Traefik** (`traefik-ext`)
- Dashboard cards in **Homepage** / **Dynacat** (`homepage-ext`, `dynacat-ext`)
- Health checks in **Gatus** (`gatus-ext`) and log scraping in **Alloy** (`alloy-ext`)
- Forward-auth / OIDC clients in **Authelia** (`authelia-ext`) and backups (`backup-ext`)

### NixOS Host Prerequisites

Rootless Podman Quadlet stacks require the following host-level NixOS settings (handled automatically by `nsPodman` in `nix-modules`, or add directly in a standalone NixOS flake):

```nix
{
  # Enable rootless Podman and allow binding privileged ports (<1024)
  virtualisation.podman = {
    enable = true;
    defaultNetwork.settings.dns_enabled = true;
  };
  users.users.<operator>.linger = true;
  boot.kernel.sysctl."net.ipv4.ip_unprivileged_port_start" = 0;

  # Avoid port 53 conflicts between Podman aardvark-dns and DNS stacks (e.g. Blocky)
  virtualisation.containers.containersConf.settings.network.dns_bind_port = 1153;

  # Expose security wrappers (newuidmap/newgidmap) and system binaries to user systemd units
  systemd.user.settings.Manager.DefaultEnvironment =
    "PATH=/run/wrappers/bin:/run/current-system/sw/bin:/usr/bin:/bin";

  # Workaround for nixpkgs#498524 so podman-user-wait-network-online.service resolves
  systemd.services."wait-for-network-marker" = {
    description = "Pull in network-online.target for rootless Podman network readiness";
    wantedBy = ["default.target"];
    wants = ["network-online.target"];
    serviceConfig.Type = "oneshot";
    script = "true";
  };
}
```

### Home Manager Module Wiring

Import `inputs.nix-quadlet-stacks.homeModules.default` (which includes `quadlet-nix.homeManagerModules.quadlet`; use `stackModules.default` instead if you already import `quadlet-nix` separately), enable Quadlet with `autoEscape`, and configure `hmStacks.common`:

```nix
{config, inputs, ...}:
{
  imports = [
    inputs.nix-quadlet-stacks.homeModules.default
  ];

  virtualisation.quadlet = {
    enable = true;
    autoEscape = true;
  };

  hmStacks = {
    common = {
      hostName = "server";
      domain = "example.com";
      uid = 1000;
      gid = 100;
      timeZone = "UTC";
    };

    homepage.enable = true;

    traefik = {
      enable = true;
      domain = "example.com";
      acmeChallenge = "dns";
      cfDnsApiToken = config.sops.secrets."traefik/cf_dns_api_token".path;
    };

    vaultwarden = {
      enable = true;
      adminToken = config.sops.secrets."vaultwarden/admin_token".path;
    };
  };
}
```

Secrets are passed as `lib.types.path` options and injected into containers as native Podman secrets via `stack-secrets`. Note that `nix-quadlet-stacks` uses `pipe-operators` (`|>`), so enable `"pipe-operators"` in `nix.settings.experimental-features`.

---

## Available Stacks

All stacks are explicitly imported in `quadlet-stacks/default.nix`. This list is kept in sync automatically by `/nix-platform-documenter`:

<!--
Documentation Policy:
Individual stack README.md files and the stack list below are generated automatically.
Never manually edit stack READMEs — see AGENTS.md §6 and /nix-platform-documenter.
-->
<!-- BEGIN:AUTO_LIST -->

| Stack Name                                                      | Module Path       | Purpose & Description                                                            |
| :-------------------------------------------------------------- | :---------------- | :------------------------------------------------------------------------------- |
| **[Actual Budget](quadlet-stacks/actualbudget/README.md)**      | `actualbudget`    | Privacy-first personal finance app and sync server.                              |
| **[Alertmanager](quadlet-stacks/alertmanager/README.md)**       | `alertmanager`    | Handles and routes alerts.                                                       |
| **[Alloy](quadlet-stacks/alloy/README.md)**                     | `alloy`           | Collects, processes, and routes telemetry data.                                  |
| **[Authelia](quadlet-stacks/authelia/README.md)**               | `authelia`        | Provides Single Sign-On and user authentication.                                 |
| **[Blocky](quadlet-stacks/blocky/README.md)**                   | `blocky`          | Proxies DNS requests and blocks ads.                                             |
| **[CrowdSec](quadlet-stacks/crowdsec/README.md)**               | `crowdsec`        | Provides collaborative threat prevention and IP blocking.                        |
| **[Dynacat](quadlet-stacks/dynacat/README.md)**                 | `dynacat`         | Dynamic dashboard for aggregating feeds, widgets, and services.                  |
| **[Eclipse Mosquitto](quadlet-stacks/mosquitto/README.md)**     | `mosquitto`       | Lightweight MQTT message broker for IoT and home automation.                     |
| **[ESPHome](quadlet-stacks/esphome/README.md)**                 | `esphome`         | Control ESP8266 and ESP32 microcontrollers via simple configuration files.       |
| **[Firefox Sync](quadlet-stacks/syncstorage-rs/README.md)**     | `syncstorage-rs`  | Mozilla Firefox Syncstorage & Tokenserver (syncstorage-rs).                      |
| **[Forgejo](quadlet-stacks/forgejo/README.md)**                 | `forgejo`         | Git Server.                                                                      |
| **[Forgejo Runner](quadlet-stacks/forgejo-runner/README.md)**   | `forgejo-runner`  | Actions runner for Forgejo.                                                      |
| **[Gatus](quadlet-stacks/gatus/README.md)**                     | `gatus`           | Monitors service health and uptime dynamically.                                  |
| **[Grafana](quadlet-stacks/grafana/README.md)**                 | `grafana`         | Visualizes metrics, logs, and traces interactively.                              |
| **[Headscale](quadlet-stacks/headscale/README.md)**             | `headscale`       | An open source, self-hosted implementation of the Tailscale coordination server. |
| **[Home Assistant](quadlet-stacks/homeassistant/README.md)**    | `homeassistant`   | Controls and automates smart home devices.                                       |
| **[Homepage](quadlet-stacks/homepage/README.md)**               | `homepage`        | Hosts a customizable application dashboard.                                      |
| **[Immich](quadlet-stacks/immich/README.md)**                   | `immich`          | Manages, organizes, and backs up photos.                                         |
| **[Jellyfin](quadlet-stacks/jellyfin/README.md)**               | `jellyfin`        | Media Server.                                                                    |
| **[llama.cpp](quadlet-stacks/llama-cpp/README.md)**             | `llama-cpp`       | Local LLM inference server with OpenAI/Anthropic-compatible API and web UI.      |
| **[LLDAP](quadlet-stacks/lldap/README.md)**                     | `lldap`           | Provides lightweight LDAP user directory services.                               |
| **[Loki](quadlet-stacks/loki/README.md)**                       | `loki`            | Aggregates and queries system application logs.                                  |
| **[Matter Server](quadlet-stacks/matter-server/README.md)**     | `matter-server`   | Matter Controller and server implementation in JavaScript.                       |
| **[n8n](quadlet-stacks/n8n/README.md)**                         | `n8n`             | Automates workflows using a visual editor.                                       |
| **[Node-RED](quadlet-stacks/node-red/README.md)**               | `node-red`        | Flow-based low-code programming for event-driven applications.                   |
| **[Ntfy](quadlet-stacks/ntfy/README.md)**                       | `ntfy`            | Sends push notifications to mobile and web.                                      |
| **[Ollama](quadlet-stacks/ollama/README.md)**                   | `ollama`          | Local large language model runner and API server.                                |
| **[Paperless](quadlet-stacks/paperless/README.md)**             | `paperless`       | Document Management System.                                                      |
| **[Podman Exporter](quadlet-stacks/podman-exporter/README.md)** | `podman-exporter` | Exports Podman container metrics.                                                |
| **[Prometheus](quadlet-stacks/prometheus/README.md)**           | `prometheus`      | Collects and stores time-series monitoring metrics.                              |
| **[Socket Proxy](quadlet-stacks/socket-proxy/README.md)**       | `socket-proxy`    | Security proxy for the Docker/Podman Socket.                                     |
| **[Traefik](quadlet-stacks/traefik/README.md)**                 | `traefik`         | Routes and load-balances HTTP networking traffic.                                |
| **[Vaultwarden](quadlet-stacks/vaultwarden/README.md)**         | `vaultwarden`     | Manages and secures user passwords.                                              |
| **[Z-Wave JS UI](quadlet-stacks/zwave-js-ui/README.md)**        | `zwave-js-ui`     | Z-Wave control panel and MQTT gateway.                                           |
| **[Zigbee2MQTT](quadlet-stacks/zigbee2mqtt/README.md)**         | `zigbee2mqtt`     | Zigbee to MQTT bridge.                                                           |

### Dormant, Reference & Retired Stacks

- [`frpc`](quadlet-stacks/frpc/README.md): Fast Reverse Proxy client for publishing local services and game servers to an frps server.
- [`frps`](quadlet-stacks/frps/README.md): Fast Reverse Proxy server for exposing internal services and game ports.
- [`maddy`](quadlet-stacks/maddy/README.md): Composable all-in-one mail server.
- [`navidrome`](quadlet-stacks/navidrome/README.md): Music Server and Streamer.
- [`openobserve`](quadlet-stacks/openobserve/README.md): Stores, visualizes and analyzes telemetry data.
- [`otelcol-contrib`](quadlet-stacks/otelcol-contrib/README.md): Collects and routes telemetry data.
- [`pangolin`](quadlet-stacks/pangolin/README.md): Secure identity-based remote access powered by WireGuard.
- [`pangolin-cli`](quadlet-stacks/pangolin-cli/README.md): Official containerized version of the Pangolin CLI tool and VPN client.
- [`pangolin-newt`](quadlet-stacks/pangolin-newt/README.md): Provides lightweight, client-side agent for the Pangolin.
- [`template`](quadlet-stacks/template/default.nix): Canonical starter template for authoring new stacks (validated in CI).
- [`test`](quadlet-stacks/test/README.md): Provides a testing environment for stacks.
- [`wireguard`](quadlet-stacks/wireguard/README.md): Fast, modern, secure VPN tunnel.

<!-- END:AUTO_LIST -->

---

## Adding a Stack

Start from the canonical scaffold at [quadlet-stacks/template/default.nix](quadlet-stacks/template/default.nix), register the new stack alphabetically in `quadlet-stacks/default.nix`, and run `gen-docs` to generate its documentation. See [ARCHITECTURE.md](ARCHITECTURE.md) for extension contracts and the 4-tier provisioning model.

---

## Acknowledgments

- **[Tarow/nix-config](https://github.com/Tarow/nix-config)** — Inspiration for NixOS and Home Manager structure.
- **[Tarow/nix-podman-stacks](https://github.com/Tarow/nix-podman-stacks)** — Inspiration for rootless podman container stack integration (uses `services.podman`; this platform uses `quadlet-nix`).
- **[SEIAROTg/quadlet-nix](https://github.com/SEIAROTg/quadlet-nix)** — NixOS and Home Manager module powering rootless Podman Quadlet stacks.
