# Gatus Stack

Monitors service health and uptime dynamically

**Official Documentation & Config Instructions**: <https://gatus.io/docs>

## Example Configuration

*File: `systems/<host>/stacks-vops.nix`*

```nix
hmStacks.gatus = {
  enable = true;
  extraEndpoints = [ ];
  ntfyAlertToken = config.sops.secrets."gatus/ntfy_alert_token".path;
  settings = {
      # settings
    };
  oidc = {
    enable = true;
    clientSecret = config.sops.secrets."gatus/oidc_client_secret".path;
    clientSecretHash = config.sops.secrets."gatus/oidc_client_secret_hash".path;
  };
};
```

## Configuration Options

> Common stack options (storage paths, proxy, metrics) are documented in [ARCHITECTURE.md](../../ARCHITECTURE.md#5-common-stack-options).

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `extraEndpoints` | `listOf (attribute set)` | `[ ]` | List of additional Gatus endpoint definitions to monitor directly. <https://gatus.io/docs/endpoints> |
| `ntfyAlertToken` | `null or path` | `if config.hmStacks.ntfy.enable then config.hmStacks.ntfy.ntfyAlertToken else null` | Path to the ntfy admin token secret file (NTFY_ALERT_TOKEN). |
| `settings` | `path or YAML 1.1 value` | `{ }` | Structured configuration settings for Gatus. Serialized to YAML and mounted via `stack-files`. Override with a custom path to supply an external file. <https://gatus.io/docs> |

## OIDC SSO Integration

This stack has built-in support for single sign-on (SSO) authentication using Authelia OIDC.
Enable it in your host's configuration under `hmStacks.gatus.oidc.enable = true`.
For options and group definitions, refer to the [ARCHITECTURE.md OIDC section](../../ARCHITECTURE.md#6-oidc-sso-integration).

