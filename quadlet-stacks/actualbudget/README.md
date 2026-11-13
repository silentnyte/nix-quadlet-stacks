# Actual Budget Stack

Privacy-first personal finance app and sync server

**Official Documentation & Config Instructions**: <https://actualbudget.org/docs/install/docker>

## Additional Instructions & Links

Configuration docs: <https://actualbudget.org/docs/config/>
Authelia OIDC docs: <https://www.authelia.com/integration/openid-connect/clients/actual-budget/>
Actual Budget OAuth docs: <https://actualbudget.org/docs/config/oauth-auth/>

## Example Configuration

*File: `systems/<host>/stacks-vops.nix`*

```nix
hmStacks.actualbudget = {
  enable = true;
  imageVersion = "x.y.z"; # Replace with desired version tag
  settings = {
      # settings
    };
  trustedProxies = [ ];
  uploadFileSizeLimitMB = 20;
  oidc = {
    enable = true;
    clientSecret = config.sops.secrets."actualbudget/oidc_client_secret".path;
    clientSecretHash = config.sops.secrets."actualbudget/oidc_client_secret_hash".path;
  };
};
```

## Configuration Options

> Common stack options (storage paths, proxy, metrics) are documented in [ARCHITECTURE.md](../../ARCHITECTURE.md#5-common-stack-options).

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `settings` | `null or path or JSON value` | `null` | Optional structured JSON configuration settings for Actual Budget. If provided, the file will be serialized and copied to the data directory via `stack-files`. Override with a custom path to supply an external file. |
| `trustedProxies` | `listOf str` | `[ "127.0.0.1" "10.0.1.11" ]` | List of IP addresses or CIDR blocks for trusted reverse proxies. |
| `uploadFileSizeLimitMB` | `signed integer` | `20` | Maximum size in megabytes for sync file uploads. |

## OIDC SSO Integration

This stack has built-in support for single sign-on (SSO) authentication using Authelia OIDC.
Enable it in your host's configuration under `hmStacks.actualbudget.oidc.enable = true`.
For options and group definitions, refer to the [ARCHITECTURE.md OIDC section](../../ARCHITECTURE.md#6-oidc-sso-integration).

