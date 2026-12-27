# OpenObserve Stack

Stores, visualizes and analyzes telemetry data.

**Official Documentation & Config Instructions**: <https://openobserve.ai/docs/>

## Example Configuration

*File: `systems/<host>/stacks-vops.nix`*

```nix
hmStacks.openobserve = {
  enable = true;
  imageVersion = "x.y.z"; # Replace with desired version tag
  adminPassword = config.sops.secrets."openobserve/admin_password".path;
  adminPasswordBase64 = config.sops.secrets."openobserve/admin_password_base64".path;
  adminUser = {
    displayName = "value";
    email = "admin@example.com";
    userName = "admin";
  };
  alertDestinations = config.sops.secrets."openobserve/alert_destinations".path;
  alertTemplates = config.sops.secrets."openobserve/alert_templates".path;
  alerts = config.sops.secrets."openobserve/alerts".path;
  dashboards = [ ];
  enableConfigProvisioning = false;
  organization = "default";
  oidc = {
    enable = true;
    clientSecret = config.sops.secrets."openobserve/oidc_client_secret".path;
    clientSecretHash = config.sops.secrets."openobserve/oidc_client_secret_hash".path;
  };
};
```

## Configuration Options

> Common stack options (storage paths, proxy, metrics) are documented in [ARCHITECTURE.md](../../ARCHITECTURE.md#5-common-stack-options).

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `adminPassword` | `path` | `None` | Path to the OpenObserve root user password secret file (ZO_ROOT_USER_PASSWORD). |
| `adminPasswordBase64` | `path` | `None` | Path to the base64-encoded admin password secret file (ADMIN_PASSWORD_BASE64). |
| `adminUser.displayName` | `null or str` | `null` | Optional human-readable display name. |
| `adminUser.email` | `str` | `"admin@example.com"` | Email address for account setup, notifications, or TLS certificates. |
| `adminUser.userName` | `str` | `"admin"` | Login username. |
| `alertDestinations` | `listOf path` | `[ ./provision/alert-destination-ntfy.json ]` | List of OpenObserve alert destination JSON files to provision. These define where notifications are sent (e.g., Slack, ntfy). <https://openobserve.ai/docs/user-guide/management/alert-destinations/> |
| `alertTemplates` | `listOf path` | `[ ./provision/alert-template-ntfy.json ]` | List of OpenObserve alert template JSON files to provision. These templates define the format of alert notifications. <https://openobserve.ai/docs/user-guide/management/templates/> |
| `alerts` | `listOf path` | `[ ./provision/alert-warn-error-logs.json ]` | List of OpenObserve alert JSON files to provision. These define the conditions that trigger notifications and link them to destinations. <https://openobserve.ai/docs/user-guide/alerts/alert-conditions/> |
| `dashboards` | `attrsOf listOf path` | *Discovered from enabled stacks* | Attribute set of stack names to their dashboard JSON files |
| `enableConfigProvisioning` | `bool` | `false` | Whether to enable Automatic configuration provisioning for OpenObserve (dashboards, alert templates, alert destinations). |
| `organization` | `str` | `"default"` | The OpenObserve organization name. |

## OIDC SSO Integration

This stack has built-in support for single sign-on (SSO) authentication using Authelia OIDC.
Enable it in your host's configuration under `hmStacks.openobserve.oidc.enable = true`.
For options and group definitions, refer to the [ARCHITECTURE.md OIDC section](../../ARCHITECTURE.md#6-oidc-sso-integration).

