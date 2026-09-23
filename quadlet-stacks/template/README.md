# Quadlet Stack Template

This directory contains the boilerplate and reference design for all container stacks inside the `nix-quadlet-stacks` repository. 

All container stack modules in this repository (e.g. `immich`, `forgejo`, `vaultwarden`) inherit common behaviors, configuration patterns, and integrations from the core framework. This document serves as the canonical reference for those shared options and behaviors.

---

## Folder Structure

A typical container stack directory follows this structure:

```text
quadlet-stacks/<stack-name>/
├── default.nix          # Entrypoint (defines module options and the quadlet container/pod)
├── oidc.nix             # SSO registration with Authelia & LDAP group bootstrapping (optional)
├── README.md            # Brief overview of the service and specific non-common options
└── settings-config.nix  # Service-specific configuration values (optional)
```

---

## Common Configuration Options

Every container stack automatically inherits several options defined in `stack-common.nix` and `template/default.nix`.

### Stack-Specific Boilerplate Options

These are defined inside the `options.hmStacks.${stack}` block in the stack's `default.nix`:

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `enable` | `boolean` | `false` | Whether to deploy the container stack. |
| `imageVersion` | `string` | `"latest"` | The specific container image tag/version to run. |
| `port` | `string` | *Varies* | The internal container port exposed to the reverse proxy or network. |
| `adminUser` | `attribute set` | `systemInfo.adminUser` | User registry metadata (email, displayName) used to bootstrap the admin account. |
| `settingsFile` | `serialized path` | *Generated* | Nix attribute set automatically serialized to YAML/JSON/TOML/INI and placed inside the container. |
| `grafanaDashboards` | `list of paths` | `./grafana_dashboard.json` (if exists) | Dashboard JSON files to provision in Grafana for monitoring this service. |
| `openobserveDashboards` | `list of paths` | `./o2_dashboard.json` (if exists) | Dashboard JSON files to provision in OpenObserve. |

### Global Path & Service Options (`hmStacks.common`)

These are configured once per host to direct where files and logs go:

- `stacksConfigDir`: Base path for mutable configurations (default: `/persist/home/vops/stacks/config`).
- `stacksDataDir`: Base path for persistent data (default: `/persist/home/vops/stacks/data`).
- `stacksMediaDir`: Base path for media files (default: `/persist/media`).
- `socketLocation`: Path to the user's Podman socket (default: `/run/user/<uid>/podman/podman.sock`).
- `authUrl`: OIDC authentication endpoint (e.g. `https://auth.example.com`).
- `smtp.*`: SMTP mail server options (host, port, username, password, fromAddress) for service notifications.

---

## Automatic Core Behaviors (Under the Hood)

When a stack is enabled (`enable = true`), the core framework (`stack-defaults.nix`) automatically injects the following settings into the generated Systemd unit:

1. **Auto-Start & Restart Policy**: Standalone units are set to auto-start with Systemd and restart automatically on failure.
2. **Container Auto-Updates**: Standardised container auto-update policy is set to `registry` via Quadlet.
3. **Timezone Synchronization**: Automatically mounts the host's `/etc/localtime` and `/etc/timezone` as read-only, and sets the `TZ` environment variable.
4. **Proxy Network Integration**: Standalone containers are automatically attached to the Traefik reverse proxy network (`traefik-proxy`).
5. **Local Hosts mapping**: Dynamically injects `auth.<domain>:169.254.1.2` so containers can perform loopback OIDC discovery using the host's IP.
6. **Directory Provisioning**: Scans all container volume paths and runs `mkdir -p` before startup, eliminating manual directory creation.
7. **IP Uniqueness Checks**: Validates at evaluation time that no two containers or pods share the same IP address on the virtual network.

---

## Advanced Storage Patterns

To avoid issues with read-only Nix store mounts or lock-file collisions, the framework provides helper options on `virtualisation.quadlet.containers.<name>`:

### 1. `stack-files`
Declaratively copies configuration files from the Nix store to a mutable destination before starting the container:
```nix
stack-files = [
  "${cfg.settingsFile}:${configDir}/config.yaml"
];
```
Format is `"src:dest"` or `"src:dest:mode"`. The framework runs `install -D -m <mode> <src> <dest>` on every startup to keep files synced with Nix changes while ensuring safe permissions (default mode `0440`).

### 2. `stack-secrets`
Exposes sops-decrypted secret files directly to Podman's native secret storage, avoiding environment file injection:
```nix
stack-secrets = {
  "db_password" = {
    source = cfg.dbPassword;
    type   = "file"; # Default, mounts to /run/secrets/db_password
  };
  "api_key" = {
    source = cfg.apiKey;
    type   = "env";
    target = "API_KEY"; # Injects as env variable API_KEY
  };
};
```
The framework wraps these operations in a shell script synchronized with `flock` on `/tmp/podman-secret-$USER.lock` to prevent parallel Systemd startup tasks from corrupting the Podman database.

---

## OIDC Configuration

If OIDC SSO support is enabled for a stack:
1. It registers the client with Authelia (`hmStacks.authelia.oidc.clients.<name>`).
2. Bootstraps user and admin LDAP groups inside LLDAP (`hmStacks.lldap.bootstrap.groups.<stack>_user` and `<stack>_admin`).
3. Passes the OIDC credentials (`OIDC_CLIENT_ID`, `OIDC_ISSUER_URL`, and OIDC secrets) into the container environment.

---

## How to Derive a New Module from this Template

1. **Copy the directory**: Copy `quadlet-stacks/template` to `quadlet-stacks/<your-stack-name>`.
2. **Rename references**: Open `default.nix` (and `oidc.nix` if needed) and replace all instances of `<stack-name>` and `<Display Name>` with your new stack's details.
3. **Configure metadata**: Define the correct `displayName`, `group`, and `description` inside the `stackMetadata` attribute set.
4. **Adjust Ports & Image**: Update the default `port` and the container `image` string inside the containerConfig block.
5. **Declare Secrets/Files**: Set up any required configuration files or secrets using `stack-files` or `stack-secrets`.
6. **Write documentation**: Create a basic `README.md` pointing to this template and listing any stack-specific options.
