# Quadlet Stacks Architecture & Extension System

This document explains the architecture of `nix-quadlet-stacks`, detailing how high-level abstractions (`meta.*`, `stack-*`, and `*-ext`) translate into low-level Podman Quadlet directives, Systemd unit settings, and container configurations.

---

## 1. Architectural Philosophy

Writing raw Quadlet files (`.container`, `.pod`, `.network`) directly in Nix leads to massive duplication:
- Every container needs timezone mounts, restart policies, and rootless user namespace settings.
- Reverse proxy labels, dashboard widgets, and health-checks require repetitive boilerplate across every stack.
- Podman network IP collisions and pod member relationships are difficult to coordinate manually.

`nix-quadlet-stacks` resolves this with a **declarative extension and defaults pipeline**:
1. Stacks declare their high-level identity, networking, and observability in a concise `meta` block (or `stack-*` options).
2. Central modules (`stack-defaults.nix`, `stack-files.nix`, `stack-secrets.nix`, `stack-sockets.nix`) and extension modules (`traefik-ext`, `homepage-ext`, `gatus-ext`, `alloy-ext`) automatically compute and emit the low-level Quadlet keys, systemd drop-ins, labels, and pre-start scripts.

```mermaid
graph TD
    Stack[Stack Module e.g. prometheus/default.nix] -->|meta.port, meta.ip, ...| Meta[stack-defaults.nix]
    Stack -->|stack-files| StackFiles[stack-files.nix]
    Stack -->|stack-secrets| StackSecrets[stack-secrets.nix]
    Stack -->|stack-sockets| StackSockets[stack-sockets.nix]

    Meta --> TraefikExt[traefik-ext.nix]
    Meta --> HomepageExt[homepage-ext.nix]
    Meta --> GatusExt[gatus-ext.nix]
    Meta --> AlloyExt[alloy-ext.nix]

    Meta -->|AutoUpdate, Restart, Networks, TZ, Volumes| QuadletOut[Quadlet .container & .pod]
    TraefikExt -->|Traefik Labels| QuadletOut
    HomepageExt -->|Homepage Labels| QuadletOut
    GatusExt -->|Dynamic Gatus Endpoints| GatusConfig[gatus config.yaml]
    AlloyExt -->|Alloy Scrape Jobs| AlloyConfig[alloy config.alloy]
    StackFiles -->|ExecStartPre install -D| SystemdService[Systemd Unit Drop-ins]
    StackSecrets -->|ExecStartPre podman secret create| SystemdService
    StackSockets -->|Systemd .socket units| SocketsOut[Systemd .socket]
```

---

## 2. The Cause & Effect Reference Matrix

This matrix maps high-level options to the exact low-level directives generated under the hood.

### A. Core `meta.*` Options (Single Source of Truth)

All stacks define common service metadata under `meta.*`. These options cascade into Quadlet directives, network rules, and extensions:

| `meta.*` Option | Consumers / Handlers | Directives & Mechanics Generated |
|---|---|---|
| `meta.ip = "192.0.2.14"` | `stack-defaults.nix` | **Standalone container**: Injects `containerConfig.networks = [ "traefik-proxy:ip=192.0.2.14" ]`.<br>**Pod container**: Injects `podConfig.networks = [ "traefik-proxy:ip=192.0.2.14" ]` onto the parent `.pod`. Enforced by collision-prevention assertions. |
| `meta.port = "8080"` | `stack-defaults.nix`<br>`traefik-ext.nix`<br>`homepage-ext.nix`<br>`dynacat-ext.nix` | When non-empty, auto-enables integrations:<br>• `traefik-ext.enable = true` (generates router, loadbalancer service, middleware labels)<br>• `homepage-ext.enable = true` (generates dashboard discovery labels)<br>• Sets `meta.internalUrl = "http://${internalHost}:${port}"`<br>• Sets default service URL in `dynacat-ext.url`. |
| `meta.subdomain = "app"` | `stack-defaults.nix`<br>`traefik-ext.nix` | Sets `meta.externalHost = "${subdomain}.${traefikConfig.domain}"` (or apex domain if empty). Sets Traefik host routing rule `Host('app.<domain>')`. |
| `meta.expose = true` | `stack-defaults.nix`<br>`traefik-ext.nix` | Controls route accessibility:<br>• `false`: Attaches `private-chain@file` middleware (LAN/VPN only).<br>• `true`: Attaches `public-chain@file` middleware (rate limiting, security headers, CrowdSec bouncer). |
| `meta.displayName = "App"` | `homepage-ext.nix`<br>`dynacat-ext.nix`<br>`gatus-ext.nix` | Auto-populates `homepage-ext.displayName` (`homepage.name` label), `dynacat-ext.name`, and `gatus-ext.displayName` for dashboards and monitoring. |
| `meta.group = "Media"` | `homepage-ext.nix`<br>`dynacat-ext.nix`<br>`gatus-ext.nix` | Auto-populates `homepage-ext.group` (`homepage.group` label), `dynacat-ext.category` (dashboard section), and `gatus-ext.group`. |
| `meta.icon = "app.png"` | `homepage-ext.nix`<br>`dynacat-ext.nix` | Auto-populates `homepage-ext.icon` (`homepage.icon` label) and `dynacat-ext.icon`. |
| `meta.description = "..."` | `homepage-ext.nix`<br>`dynacat-ext.nix` | Auto-populates `homepage-ext.description` (`homepage.description` label) and `dynacat-ext.description`. |
| `meta.parent = "app"` | `dynacat-ext.nix` | Designates a parent container; child services automatically inherit `dynacat-ext.category` from the parent. |
| `meta.healthPath = "/ready"` | `stack-defaults.nix`<br>`gatus-ext.nix` | When non-empty, auto-enables `gatus-ext.enable = true`. Generates a Gatus endpoint check targeting `${meta.internalUrl}/ready` with condition `[STATUS] == 200`. |
| `meta.healthConditions` | `gatus-ext.nix` | Overrides default Gatus health evaluation conditions (e.g. `[ "[STATUS] == 200" "[BODY] == OK" ]`). |
| `meta.metricsPort = "9090"` | `stack-defaults.nix`<br>`alloy-ext.nix` | Auto-enables metrics scraping: injects `alloy.metrics-target = "<internalHost>:9090"` and `alloy.metrics-path = meta.metricsPath` (default `/metrics`). |
| `meta.logging = true` | `stack-defaults.nix`<br>`alloy-ext.nix` | Sets `alloy-ext.loggingEnable = true`, enabling centralized Alloy/Loki journald log collection for the container. |
| `meta.alertTier = 5` | `stack-defaults.nix`<br>`alloy` | Sets ntfy-aligned alert tier (`5`, `4`, `3`, `2`, `0`; default `4`, `5` for core infra/`gatus`/`immich`) for Alloy/Loki logs and seeds `meta.gatusAlertTier` (clamped `5`–`3` so Gatus never silences downtime). Pod sidecars inherit via `meta.parent`. |
| `meta.socketProxy = true` | `stack-defaults.nix`<br>`socket-proxy-ext.nix` | Auto-enables `socket-proxy-ext.enable = true`. Injects `socket-proxy` network or mounts host Docker/Podman socket directly. |
| `meta.hostNetwork = true` | `stack-defaults.nix` | Sets `containerConfig.networks = ["host"]` and skips automatic `traefik-proxy` and `addHosts` injection. |
| `meta.edge.{enable,mode}` | `stack-defaults.nix`<br>`edge-ingress-gen` | Controls discoverability and default access control mode (`"public"`, `"private"`, `"blocked"`) for edge ingress routing. |

---

### B. Extension Modules (`*-ext.nix`) Contract Summary

| Extension Module | Trigger / Auto-Populated By | Output Directives & Actions |
|---|---|---|
| `traefik-ext.nix` | Auto: `meta.port`, `meta.subdomain`, `meta.expose`, `meta.internalHost` | Generates Traefik router/service/middleware config (`dynamicConfigExport` for the default `"file"` provider, or `containerConfig.labels` when `provider = "docker"`). |
| `homepage-ext.nix` | Auto: `meta.port`, `meta.group`, `meta.displayName`, `meta.icon`, `meta.description`, `meta.externalUrl`, `meta.internalUrl` | Injects Homepage service discovery labels (`homepage.group`, `homepage.name`, `homepage.icon`, `homepage.href`, `homepage.description`, widgets). |
| `dynacat-ext.nix` | Auto: `meta.group`, `meta.displayName`, `meta.icon`, `meta.description`, `meta.parent`, `meta.externalUrl` | Groups containers by `category` and generates Dynacat Docker container monitoring widgets for dashboard tracking. |
| `gatus-ext.nix` | Auto: `meta.healthPath`, `meta.internalUrl`, `meta.healthConditions`, `meta.displayName`, `meta.group` | Generates dynamic HTTP health-check endpoints collected into Gatus `config.yaml` with alerts and response conditions. |
| `alloy-ext.nix` | Auto: `meta.metricsPort`, `meta.internalHost`, `meta.metricsPath`, `meta.logging` | Injects `alloy.metrics-target` and `alloy.metrics-path` labels for Prometheus scraping; enables journald log forwarding. |
| `backup-ext.nix` | **Explicit opt-in**: `backup-ext.type = "postgres" \| "sqlite"` | Declares database dump metadata discovered by `nix-systems`'s `mkDatabaseDumpHooks` for pre-backup `pg_dumpall` / SQLite `.backup`. |
| `socket-proxy-ext.nix` | Auto: `meta.socketProxy` | When `useProxy` (`socket-proxy.enable`), injects `socket-proxy` network (standalone containers only) and sets `socketHost = "tcp://socket-proxy:2375"`. When direct, mounts `targetLocation` (defaults to `/var/run/docker.sock`). |
| `authelia-ext.nix` | **Explicit opt-in**: `authelia-ext.enable = true` (No `meta` triggers) | Injects `"authelia"` into `traefik-ext.extraMiddleware`, placing the route behind Authelia ForwardAuth SSO. |

---

### C. Core Infrastructure Directives

| High-Level Abstraction | Handled In | Underlying Directives & Mechanics Generated |
|---|---|---|
| `containerConfig.volumes = [...]` | `stack-defaults.nix` | Parses host-side volume paths (`host:container[:opts]`). Emits `serviceConfig.ExecStartPre = [ "mkdir -p ..." ]` before container launch to prevent root-owned auto-creation. |
| `stack-files = [ "src:dest[:mode]" ]` | `stack-files.nix` | Copies immutable Nix store files to mutable target paths before start via `install -D -m <mode> <src> <dest>`. |
| `stack-secrets."name" = { source = path; ... }` | `stack-secrets.nix` | **Pattern A (`type = "file"`)**: Native Quadlet `Secret=name` at `/run/secrets/name`.<br>**Pattern B (`type = "env"`)**: Native secret env `Environment=TARGET=secret:name`.<br>Pre-creates secrets in `ExecStartPre`. |
| `stack-sockets = [ { port = 80; ... } ]` | `stack-sockets.nix` | Creates companion Systemd `.socket` units (e.g. `<unit>-80.socket`). Passes file descriptor to rootless container without host root privileges. |
| `meta.socketProxy = true` | `socket-proxy-ext.nix` | Injects `containerConfig.networks = [ "socket-proxy" ]` (standalone only) and sets `socketHost = "tcp://socket-proxy:2375"`. When `false`, mounts host socket via `containerConfig.volumes`. |

---

## 3. Pods vs. Standalone Containers

Quadlet treats standalone containers and pods differently. `stack-defaults.nix` automatically accounts for these differences:

### Standalone Containers (`isNotPOD = true`)
- **Lifecycle**: `autoStart = true`, `serviceConfig.Restart = "on-failure"`.
- **Networking**: Joins the `traefik-proxy` network directly via `containerConfig.networks`.
- **Systemd Service**: Runs as `<name>.service`.

### Pod Containers (`isNotPOD = false`)
- **Lifecycle**: `autoStart = false`. The parent pod (`<stackName>-pod.service`) controls the lifecycle of all member containers. Containers set `unitConfig.PartOf = "<stackName>-pod.service"`.
- **Networking**: Containers inside a pod **cannot** specify `networks` (Podman prohibits this). All containers share `localhost` inside the pod.
- **IP Inheritance**: If any member container sets `meta.ip`, `podDefaults` automatically inherits that IP and assigns `podConfig.networks = [ "traefik-proxy:ip=<meta.ip>" ]` to the parent pod. An assertion verifies that multiple containers in the same pod do not attempt to set conflicting IPs.

---

## 4. Library Helpers (`lib/default.nix`)

Shared helpers in `lib/default.nix` are exposed either automatically via `_module.args` (from `stack-common.nix`) or on demand via `pkgs.callPackage ../../lib { inherit config; }`:

| Helper | Injection | Purpose |
|---|---|---|
| `mkSettingsOption` | `_module.args` | Unified `settings` option (`types.either types.path format.type`) attaching `__toString` and `__format` so attrsets serialize lazily in `stack-files` or string interpolation while remaining inspectable as Nix attributes. |
| `mkUserType` / `userType` | `_module.args` | Open `types.submodule` helper (`userName`, `email`, optional `displayName`, plus freeform host attrs) for `adminUser` and provisioning records. `userType` pre-fills defaults from `hmStacks.common.adminUser`. |
| `linesFormat` | `_module.args` | `pkgs.formats`-compatible helper for plain line-based config files (`types.lines` + `pkgs.writeText`). |
| `haYaml` | `_module.args` | YAML format helper that unquotes Home Assistant custom tags (`!include`, `!secret`, `!env_var`). |
| `mkGomplateScript` | `callPackage ../../lib` | Generates an `ExecStartPre` script rendering runtime templates via `gomplate` (mode `0600`) for apps requiring secret values inside config files. |

---

## 5. Common Stack Options

Every container stack automatically inherits global host options from `hmStacks.common` (`stack-common.nix`) alongside standard boilerplate options declared in `options.hmStacks.<stack>`:

### Global Host Options (`hmStacks.common`)

Configured once per host/user to direct storage paths and shared endpoints:

| Option | Default | Purpose |
|---|---|---|
| `hostName` | `"localhost"` | Host name label used for observability, dashboards, and alerts. |
| `systemName` | `cfg.hostName` | Logical system identifier for per-host pages and OIDC client naming. |
| `domain` | `"example.com"` | Primary DNS base domain for stacks. |
| `subdomain` | `cfg.hostName` | Per-host subdomain label appended under `domain`. |
| `adminUser` | `{}` (`userName = "admin"`, `email = "admin@${cfg.domain}"`) | Default administrative user record (`mkUserType` open submodule) for stack bootstrapping and alerts. |
| `uid` / `gid` | `1000` / `100` | POSIX UID/GID of the rootless container operator user. |
| `hostIP` / `hostIPv6` | `null` | Optional primary IPv4/IPv6 addresses of the host. |
| `containerSubnet` | `"10.89.0"` | First 3 octets of the local Podman bridge subnet. |
| `internalCIDRs` | `[]` | Trusted LAN CIDRs allowed by internal middlewares (e.g. Traefik `private-chain`). |
| `trustedSiteCIDRs` | `cfg.internalCIDRs` | Broader site CIDRs whitelisted by CrowdSec parsers and bouncers. |
| `reverseDnsZones` | `[]` | Reverse DNS ARPA zones forwarded to `gateway` by Blocky. |
| `gateway` | `null` | Optional LAN gateway IPv4 address used by Blocky. |
| `iotSubnet` / `iotIP` | `null` | Optional IoT VLAN /24 prefix and host IPv4 address for Blocky. |
| `trustedProxies` | `null` | Optional trusted reverse proxy CIDRs passed as default to Traefik. |
| `timeZone` | `"UTC"` | IANA timezone mounted into Quadlet containers and exported as `TZ`. |
| `stacksConfigDir` | `${config.home.homeDirectory}/stacks/config` | Base path for mutable container configurations. |
| `stacksDataDir` | `${config.home.homeDirectory}/stacks/data` | Base path for persistent application data. |
| `stacksMediaDir` | `${config.home.homeDirectory}/stacks/media` | Base path for shared media libraries (bind-mounted by `nsPersistence` when `media.enable = true`). |
| `socketLocation` | `/run/user/<uid>/podman/podman.sock` | Path to the rootless user Podman socket. |
| `imageVersion{Postgres,RedisValkey,Alpine}` | pinned tags | Shared base/database container image tags tracked by Renovate. |
| `authUrl` | `null` | External Authelia OIDC issuer URL (e.g. `https://auth.example.com`). |
| `ntfyUrl` | `null` | Shared ntfy notification endpoint URL. |
| `lokiUrl` / `prometheusUrl` / `openobserveUrl` / `alertmanagerUrl` / `grafanaUrl` | `null` | Shared observability service URLs auto-populated when the corresponding stack is enabled locally or set in hub config. |
| `alertTiers` | `{}` | Per-stack or per-container alert promotion/demotion tier overrides (`5`, `4`, `3`, `2`, `0`). |
| `healthCheck.{enable,interval}` | `true` / `"20m"` | Global Quadlet container health check toggle and continuous check interval. |
| `smtp.*` | — | Shared SMTP relay settings (`host`, `port`, `username`, `password`, `fromAddress`, `fromName`, `address`). |

### Stack-Specific Boilerplate Options (`hmStacks.<stack>.*`)

Standard options exposed on stacks derived from `quadlet-stacks/template/default.nix`:

| Option | Type | Default | Description |
|---|---|---|---|
| `enable` | `bool` | `false` | Enables and deploys the container stack. |
| `imageVersion` | `str` | `"latest"` | Container image tag/version to deploy. |
| `adminUser` | `submodule` (`userType`) | `{}` (inherits `stackCommon.adminUser`) | Administrative user record used for initial account provisioning. |
| `settings` | `either path format.type` | `{}` | Unified `mkSettingsOption` configuration (Nix attrset serialized to YAML/JSON/TOML/INI, or a custom raw file path). |
| `grafanaDashboards` | `listOf path` | `./grafana_dashboard.json` (if present) | Grafana dashboard JSON files provisioned for this stack. |
| `openobserveDashboards` | `listOf path` | `./o2_dashboard.json` (if present) | OpenObserve dashboard JSON files provisioned for this stack. |

---

## 6. OIDC SSO Integration

Stacks that support Authelia OIDC import `./oidc.nix` (scaffolded from `quadlet-stacks/template/oidc.nix`). Setting `hmStacks.<stack>.oidc.enable = true`:

1. **Registers the Authelia OIDC client** under `hmStacks.authelia.oidc.clients.<stack>` with PKCE (`S256`), `redirect_uris` derived from `appCfg.meta.externalUrl`, and per-stack authorization policies (`hmStacks.authelia.settings`).
2. **Bootstraps LLDAP groups** (`${stack}_admin` and `${stack}_user`, customizable via `hmStacks.<stack>.oidc.groups.{admin,user}`) when `hmStacks.lldap.enable = true`.
3. **Provides OIDC secrets & endpoints** via `stack-secrets` (`oidc_client_secret`) using `cfg.oidc.clientSecret` / `cfg.oidc.clientSecretHash` (defaulting to `hmStacks.authelia.oidc.defaultClientSecret{,Hash}` unless overridden in `stacks-<user>.nix`).
