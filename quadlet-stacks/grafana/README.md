# Grafana Stack

Visualizes metrics, logs, and traces interactively

**Official Documentation & Config Instructions**: <https://grafana.com/docs/grafana/latest/>

## Example Configuration

*File: `systems/<host>/stacks-vops.nix`*

```nix
hmStacks.grafana = {
  enable = true;
  imageVersion = "x.y.z"; # Replace with desired version tag
  adminPassword = config.sops.secrets."grafana/admin_password".path;
  adminUser = {
    displayName = "value";
    email = "admin@example.com";
    userName = "admin";
  };
  alerting = {
      # settings
    };
  dashboardProvider = {
      # settings
    };
  dashboards = [ ];
  datasources = {
      # settings
    };
  plugins = [ ];
  pluginsProvisioning = {
      # settings
    };
  settings = {
      # settings
    };
  oidc = {
    enable = true;
    clientSecret = config.sops.secrets."grafana/oidc_client_secret".path;
    clientSecretHash = config.sops.secrets."grafana/oidc_client_secret_hash".path;
  };
};
```

## Configuration Options

> Common stack options (storage paths, proxy, metrics) are documented in [ARCHITECTURE.md](../../ARCHITECTURE.md#5-common-stack-options).

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `adminPassword` | `path` | `None` | Path to a sensitive file (e.g., API key or cert) to be mounted into the container. |
| `adminUser.displayName` | `null or str` | `null` | Optional human-readable display name. |
| `adminUser.email` | `str` | `"admin@example.com"` | Email address for account setup, notifications, or TLS certificates. |
| `adminUser.userName` | `str` | `"admin"` | Login username. |
| `alerting` | `null or path or YAML 1.1 value` | `null` | Grafana alerting rules configuration structure. Setting this option enables Grafana alerting and mounts it via `stack-files`. Serialized to YAML and mounted via `stack-files`. Override with a custom path to supply an external file. |
| `dashboardProvider` | `path or YAML 1.1 value` | `{ }` | Grafana dashboard provider configuration structure. Serialized to YAML and mounted via `stack-files`. Override with a custom path to supply an external file. |
| `dashboards` | `attrsOf listOf path` | *Discovered from enabled stacks* | Attribute set of stack names to their dashboard JSON files |
| `datasources` | `path or YAML 1.1 value` | `{ }` | Grafana datasources configuration structure. Serialized to YAML and mounted via `stack-files`. Override with a custom path to supply an external file. |
| `plugins` | `listOf str` | `[ ]` | List of Grafana plugins to install via GF_INSTALL_PLUGINS environment variable. |
| `pluginsProvisioning` | `path or YAML 1.1 value` | `{ apiVersion = 1; apps = [ ]; }` | Grafana plugins provisioning configuration (plugins.yaml). <https://grafana.com/docs/grafana/latest/administration/provisioning/#plugins> |
| `settings` | `path or attrsOf section of an INI file (attrs of INI atom (null, bool, int, float or str))` | `{ }` | Structured configuration settings for Grafana. Serialized to INI and mounted via `stack-files`. Override with a custom path to supply an external file. <https://grafana.com/docs/grafana/latest/setup-grafana/configure-grafana/> |

## OIDC SSO Integration

This stack has built-in support for single sign-on (SSO) authentication using Authelia OIDC.
Enable it in your host's configuration under `hmStacks.grafana.oidc.enable = true`.
For options and group definitions, refer to the [ARCHITECTURE.md OIDC section](../../ARCHITECTURE.md#6-oidc-sso-integration).

