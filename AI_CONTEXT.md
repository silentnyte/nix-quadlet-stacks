# AI Context: nix-quadlet-stacks

This repository contains **rootless Podman quadlet definitions** organized as Home Manager modules. It is consumed by `nix-system-config` as a flake input (`stackModules.default`).

## Repository Structure

```text
nix-quadlet-stacks/
├── flake.nix                    # Exports stackModules.default
├── lib/
│   └── default.nix              # Helper functions (mkPermissionCheckScript, mkGatusEndpoints, genSettingsFile, mkGomplateScript)
└── quadlet-stacks/              # Root of all stack modules
    ├── default.nix              # Explicit imports for stack-common, stack-files, stack-defaults, stack-secrets, stack-sockets, per-stack *-ext.nix, and all active stacks
    ├── stack-common.nix         # Shared hmStacks.common options (dirs, socket, shared URLs, shared image versions)
    ├── stack-defaults.nix       # Common baseline settings (autoStart, restarts, networks, stackMeta options, IP assertion)
    ├── stack-files.nix          # Declarative config-file copy support (stack-files option)
    ├── stack-secrets.nix        # Podman secrets integration natively for Quadlet (stack-secrets option)
    ├── stack-sockets.nix        # Socket activation support for containers (stack-sockets option)
    ├── <stack-name>/
    │   ├── default.nix          # Stack module (options + config)
    │   ├── oidc.nix             # OIDC client registration (optional, imported by default.nix)
    │   ├── settings-*.nix       # Config file generation helpers (imported by default.nix)
    │   └── <stack-name>-ext.nix # Per-container extension options (imported by default.nix)
    └── ...
```

## The Extension System (stack-*.nix + *-ext.nix)

The core `stack-*.nix` modules extend `virtualisation.quadlet.containers` and `virtualisation.quadlet.pods` with extra sub-options and auto-configuration. **You never need to set these manually — they are injected automatically:**

| Automatically applied to ALL containers | Source |
|---|---|
| `autoStart = true` (standalone only) | `stack-defaults.nix` |
| `serviceConfig.Restart = "always"` + limits | `stack-defaults.nix` |
| `containerConfig.autoUpdate = "registry"` | `stack-defaults.nix` |
| `containerConfig.volumes = ["/etc/localtime:...", "/etc/timezone:..."]` | `stack-defaults.nix` |
| `containerConfig.environments.TZ` | `stack-defaults.nix` |
| `containerConfig.networks = ["traefik-proxy"]` (standalone) | `stack-defaults.nix` |
| `containerConfig.addHosts` for Traefik domain + auth subdomain | `stack-defaults.nix` |
| `alloy-ext.loggingEnable` (when Alloy enabled) | `stack-defaults.nix` |
| `serviceConfig.ExecStartPre = [mkdir ...]` for volume dirs | `stack-defaults.nix` |
| `unitConfig.PartOf = <pod>.service` (for pod containers) | `stack-defaults.nix` |
| IP uniqueness assertion across all containers/pods | `stack-defaults.nix` |

Per-stack `*-ext.nix` files add further options onto `virtualisation.quadlet.containers`:

| Extension | Adds | Notes |
|---|---|---|
| `traefik-ext` | `containerConfig.labels` (Traefik router/service) | Auto-generates all labels from `subdomain`, `port`, `expose`, `extraMiddleware` |
| `homepage-ext` | `containerConfig.labels` (Homepage widget) | Adds dashboard tile |
| `gatus-ext` | Health-check target auto-registration | |
| `alloy-ext` | Log scraping config + metrics | |
| `authelia-ext` | Adds `authelia` to `traefik-ext.extraMiddleware` | Protects a route with Authelia ForwardAuth |

## Enabling a Stack (consumer side — in nix-system-config)

Stacks are enabled in `nix-system-config/systems/<host>/stacks-<user>.nix`. Files in **this** repo are never touched for per-host tuning — all configuration happens in the hub.

### File Location and Structure

```
nix-system-config/
└── systems/
    └── <host>/           # e.g. nixos-pveVM
        └── stacks-<user>.nix   # e.g. stacks-vops.nix
```

The file is a Home Manager module that receives `{ systemInfo, config, osConfig, lib, inputs, hmUser, usersInfo, ... }`.

### `hmStacks.common` — Shared Directory Paths and Version Pins

The `common` block must be set once per host. It provides shared base paths that all stacks derive their volume directories from, plus global version pins for common databases:

```nix
hmStacks.common = {
  stacksConfigDir = "${systemInfo.persistRootDir}/stacks/config";
  stacksDataDir   = "${systemInfo.persistRootDir}/stacks/data";
  stacksMediaDir  = "${systemInfo.persistRootDir}/media";
  socketLocation  = "/run/user/${toString hmUser.uid}/podman/podman.sock";
  # Optional: shared image version pins
  imageVersionPostgres     = "18-alpine3.23";
  imageVersionRedisValkey  = "8-alpine3.23";
};
```

### Shared Service URLs in `hmStacks.common`

Several URL options are available on `hmStacks.common` and are set automatically by their respective stack's `mkDefault`:

| Option | Set by |
|---|---|
| `stackCommon.authUrl` | `authelia` stack |
| `stackCommon.ntfyUrl` | `ntfy` stack |
| `stackCommon.lokiUrl` | `loki` stack |
| `stackCommon.prometheusUrl` | `prometheus` stack |
| `stackCommon.openobserveUrl` | `openobserve` stack |
| `stackCommon.alertmanagerUrl` | `alertmanager` stack |
| `stackCommon.grafanaUrl` | `grafana` stack |

Use these in stacks to reference sibling services without hardcoding URLs.

### Enabling a Stack

Each stack has at minimum `enable` and `imageVersion`. Secrets are injected here via sops secret paths — never inside this repo:

```nix
hmStacks.my-stack = {
  enable       = true;
  imageVersion = "1.2.3";

  # Path to a sops-managed secret file, bound on the consumer side
  apiToken = config.sops.secrets."my-stack/api_token".path;
};
```

### Secrets via `stack-secrets`

The preferred mechanism for injecting secrets into containers is the `stack-secrets` sub-option on each `virtualisation.quadlet.containers.<name>` entry. It maps sops secret paths to native Podman secrets — no `environmentFiles` or sops templates required.

**Mounting a secret as a file** (default, `type = "file"`):
```nix
virtualisation.quadlet.containers.my-stack.stack-secrets = {
  "api_token" = { source = cfg.apiToken; };
  # → mounted at /run/secrets/api_token inside the container
};
```

**Injecting a secret as an environment variable** (`type = "env"`):
```nix
virtualisation.quadlet.containers.my-stack.stack-secrets = {
  "db_password" = {
    source = cfg.dbPassword;
    type   = "env";
    target = "DB_PASSWORD";
  };
};
```

The `source` option always receives a `config.sops.secrets."<key>".path` value, bound in `stacks-<user>.nix` in the hub.

### Config Files via `stack-files`

The `stack-files` option declaratively copies config files from the Nix store into the container's mutable directories before each start. This replaces the old `tmpfiles.rules` and manual `ExecStartPre` script patterns.

```nix
virtualisation.quadlet.containers.my-stack.stack-files = [
  "${cfg.settingsFile}:${configDir}/config.yaml"
  "${cfg.settingsExtra}:${configDir}/extra.yaml:0640"  # optional mode
];
```

Format: `"src:dest"` or `"src:dest:mode"` (default mode `0640`). The `src` is always a Nix-store path (e.g. from `pkgs.writeText` or a `settings-*.nix` helper). The file is copied using `install -D -m <mode> <src> <dest>` on every container start. The `0640` permission ensures non-root container users (under keep-id or mapped UIDs) can read files created by the host user.

### Configuration Pattern (Standard Two-Option Contract)

Stack options for generated config files use the **Two-Option Contract** (`settings` + `settingsFile`) rather than raw `apply` hooks. This ensures consumers can either override structured keys or provide an external raw configuration file:

```nix
# In options block:
settings = mkOption {
  inherit (yaml) type;
  default = {};
  description = "Structured configuration settings for my-stack.";
};

settingsFile = mkOption {
  type = types.path;
  default = yaml.generate "config.yaml" cfg.settings;
  description = "Generated or custom configuration file path.";
};

# In config block (set default attributes):
hmStacks.my-stack.settings = mkDefault {
  server.host = "0.0.0.0";
  server.port = 8080;
};

# In container block (pass to stack-files):
stack-files = [
  "${cfg.settingsFile}:${configDir}/config.yaml"
];
```

Supported format helpers: `pkgs.formats.yaml {}`, `pkgs.formats.ini {}`, `pkgs.formats.json {}`, `pkgs.formats.toml {}`.

For companion files (`settings-*.nix`):
* **Pure static defaults**: Export a pure Nix attribute set without a function wrapper.
* **Dynamic defaults**: Accept a single attribute set argument:
  ```nix
  { lib, cfg, appCfg ? null, stackCommon ? null, systemInfo ? null, ... }:
  { ... }
  ```

### The 4-Tier Provisioning Architecture

Rootless Podman Quadlet stacks follow a strict 4-tier provisioning hierarchy:
1. **Tier 1: Native Declarative Mounts (Preferred)**:
   Use `stack-files` or direct volume mounts when the application natively supports file-based or directory-based configuration/seed discovery (e.g., Grafana dashboards/datasources, LLDAP `/bootstrap/`, Traefik dynamic files). Zero runtime bash overhead.
2. **Tier 2: Pre-Start Host Provisioning (`serviceConfig.ExecStartPre`)**:
   Use `pkgs.writeShellApplication` run on the host before container boot. Reserved for seeding missing mutable user files (e.g. Home Assistant packages pattern), extracting integrations, or patching local JSON stores. Scripts must be idempotent.
3. **Tier 3: Post-Start In-Container Execution (`serviceConfig.ExecStartPost`)**:
   Use `podman exec` inside the running container for CLI bootstrapping (e.g. `forgejo admin user create`). Scripts must poll health endpoints or include retry loops to wait for internal daemons/migrations before executing commands.
4. **Tier 4: Dedicated One-Shot Companion Container**:
   Use a secondary container with `serviceConfig.Type = "oneshot"` only when bootstrapping requires external REST API calls with tokens/credentials and cannot be performed via file mounts.

### Passing Individual Secret File Paths

For stack options that take a `lib.types.path` (e.g. a certificate or OIDC secret hash), use `config.sops.secrets."<key>".path` directly:

```nix
hmStacks.my-stack = {
  enable       = true;
  imageVersion = "1.2.3";
  adminToken   = config.sops.secrets."my-stack/admin_token".path;
};
```

### OIDC Options

Stacks with OIDC support expose an `oidc` sub-option. Secret files for client secrets and their hashes are always passed from the hub:

```nix
hmStacks.my-stack = {
  enable       = true;
  imageVersion = "1.2.3";
  oidc = {
    enable           = true;
    clientSecret     = config.sops.secrets."my-stack/oidc_client_secret".path;
    clientSecretHash = config.sops.secrets."my-stack/oidc_client_secret_hash".path;
  };
};
```

### Referencing Other Flake Inputs

The `stacks-<user>.nix` file also has access to `inputs` (the hub's flake inputs), which can be used to reference files from other flake inputs — for example, grafana dashboards from `nix-system-modules`:

```nix
hmStacks.grafana = {
  enable            = true;
  imageVersion      = "12.3";
  grafanaDashboards = mkIf osConfig.nsModules.nsNodeExporter.enable [
    "${inputs.nix-system-modules}/modules/nsNodeExporter/grafana-dashboard.json"
  ];
};
```

### Key Rules for `stacks-<user>.nix`

1. **Use `with lib;`** — Open the module with `with lib; let ... in { ... }` for concise option and helper usage (e.g. `mkIf`, `mkOption`, `types.str`).
2. **All secret paths come from here** — never hardcode paths inside `nix-quadlet-stacks`.
3. **`hmStacks.common` must be set** before any stack can resolve its data directories.
4. **`sops.secrets`** provides single-file paths bound to stack options; `stack-secrets` in the quadlet module maps them to native Podman secrets inside the container.
5. **`systemInfo`** carries host metadata (`domain`, `persistRootDir`, etc.) injected by the hub.
6. **`osConfig`** allows cross-checking NixOS-level module state (e.g. `osConfig.nsModules.nsNodeExporter.enable`).
7. **`hmUser`** provides the current user's metadata (uid, gid, userName, email).
8. **`usersInfo`** provides the full user registry from `system-users.nix`.

## Standard `let` Variables

Every stack module defines these conventional local variables in its `let … in` block:

### `stack`

A local string constant — **always use `stack` instead of the module's implicit `name`** to avoid shadowing conflicts:

```nix
stack = "my-app";
cfg   = config.hmStacks.${stack};
appCfg = config.virtualisation.quadlet.containers.${stack};
```

For pods, you may also define:
```nix
stackMain = "${stack}-main";
stackDb   = "${stack}-db";
```

### `stackMeta`

An operational and presentation contract declared directly on the container. Extension modules (`traefik-ext`, `homepage-ext`, `gatus-ext`, `alloy-ext`) read it to configure routing, populate dashboard tiles, set up health checks, and scrape metrics automatically.

Setting `port` automatically configures and enables `traefik-ext` and `homepage-ext`. Setting `healthPath` automatically configures and enables `gatus-ext`.

```nix
virtualisation.quadlet.containers.${stack} = {
  meta = meta // {
    # icon        = "${stack}.png"; # Dashboard icon (defaults to ${name}.png)
    port        = mkDefault "8080";  # Listening port (auto-enables traefik-ext & homepage-ext; stacks-vops can override)
    # subdomain   = stack;           # Reverse proxy subdomain (defaults to container name)
    # expose      = false;           # false = private LAN/VPN, true = public WAN
    healthPath  = mkDefault "/health"; # Health endpoint (auto-enables gatus-ext)
    # healthConditions = [ "[STATUS] == 200" ];
  };
  # …
};
```

### `appCfg`

A shorthand for the computed container attribute set, used to read back extension-derived values **after** they have been resolved:

```nix
appCfg = config.virtualisation.quadlet.containers.${stack};
# For pods, point at the main container:
# appCfg = config.virtualisation.quadlet.containers.${stackMain};
```

Typical uses:

| Access | Provides |
|---|---|
| `appCfg.meta.externalHost` | Public hostname without protocol (e.g. `app.domain.com`) |
| `appCfg.meta.externalUrl` | Public HTTPS URL (e.g. `https://app.domain.com`) |
| `appCfg.meta.internalHost` | Internal host address (e.g. `app` or pod name) |
| `appCfg.meta.internalUrl` | Internal HTTP base URL (e.g. `http://app:8080`) |
| `appCfg.alloy-ext.metricsEnabled` | Whether Alloy metrics scraping is active |

### Directory Variables

```nix
dataDir   = "${stackCommon.stacksDataDir}/${stack}";
configDir = "${stackCommon.stacksConfigDir}/${stack}";
# mediaDir = "${stackCommon.stacksMediaDir}/${stack}";  # if media storage needed
```

## Creating a New Stack

See the `/create-stack` skill in `.agents/skills/create-stack/SKILL.md`. The template below covers the full feature surface:

### Stack Template (`quadlet-stacks/template/default.nix`)

### OIDC Sub-Module Template (`quadlet-stacks/template/oidc.nix`)

Use this when a stack needs to register itself as an OIDC client in Authelia.

## `lib/` (`lib/default.nix`) Helpers

Available via `pkgs.callPackage ../../lib {inherit config;}`:

| Function | Purpose |
|---|---|
| `utils.mkPermissionCheckScript` | Generates an `ExecStartPre` script that verifies directory ownership before container start |
| `utils.mkGatusEndpoints` | Builds Gatus endpoint config from all containers with `gatus-ext.enable = true` |
| `utils.genSettingsFile` | Renders a `{{key}}` template file with variable substitution |
| `utils.mkGomplateScript` | Creates a gomplate-based `ExecStartPre` script for runtime config generation from sops secrets |

## Key Rules

1. **Namespace**: Always use `hmStacks.<stack-name>` for options.
2. **No `name` shadowing**: Use `stack = "<name>";` local variable, not the module's implicit `name` argument.
3. **Rootless Permissions**: Follow `.agents/rules/container-permissions.md`: leave `userns` unset for root/S6 images; set both `userns = "keep-id"` and `user = "1000:100"` for non-root images; use `:rw,U` on database/cache volume mounts in `keep-id` pods.
4. **Secrets stay in the hub**: Never reference sops secret paths inside this repo. They are passed in by `nix-system-config/systems/<host>/stacks-<user>.nix`.
5. **No boilerplate**: Do NOT set `autoStart`, `serviceConfig.Restart*`, `containerConfig.autoUpdate`, `containerConfig.networks`, or `/etc/localtime`/`/etc/timezone` — `stack-defaults.nix` handles all of these.
6. **Canonical URLs via meta**: Always derive external and internal URLs via `appCfg.meta.externalUrl` and `appCfg.meta.internalUrl` (legacy: `appCfg.traefik-ext.url`), never hardcode domain strings.
7. **Auto-Discovery**: `quadlet-stacks/default.nix` uses `lib.myLib.readSubdirs` — do not manually register new stacks.
8. **Git-track**: Stage new files with `git add` so Nix flake tools can see them, but never run `git commit` or `git push`.
9. **No 'File' Suffix**: Do NOT append `File` to the end of secret option names. (e.g. use `password`, not `passwordFile`).
10. **Template Compliance**: OIDC groups must use the `groups = { admin = ...; user = ...; }` structure. Admin users must be referenced from `cfg.adminUser` (provided by `systemInfo.adminUser`), not custom provisioning options.
11. **`settingsFile` is a Nix attrset**: Declare with `type = <fmt>.type` and `apply = <fmt>.generate "filename"`. Set defaults with `mkDefault { ... }` in the config block. Use the result via `stack-files`.
12. **No manual tmpfiles.rules**: Use `stack-files` for config file copying. Use `serviceConfig.ExecStartPre` for host directory creation only when `mkHostVolumeDirs` in `stack-defaults.nix` does not cover it.

## Stack-Specific Documentation

Some stacks have additional `README.md` files inside their directory that document specialized patterns not covered here:

| Stack | README | Key topics |
|---|---|---|
| `lldap` | [`quadlet-stacks/lldap/README.md`](./quadlet-stacks/lldap/README.md) | Bootstrap system (`bootstrap.users/groups`), `modules.sops.extraSopsFiles` for multi-user LDAP passwords, OIDC group bootstrap pattern, `assertLldapGroups` assertion helper |