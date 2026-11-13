# Vaultwarden Stack

Manages and secures user passwords

**Official Documentation & Config Instructions**: <https://github.com/dani-garcia/vaultwarden#features>

## Example Configuration

*File: `systems/<host>/stacks-vops.nix`*

```nix
hmStacks.vaultwarden = {
  enable = true;
  imageVersion = "x.y.z"; # Replace with desired version tag
  adminToken = config.sops.secrets."vaultwarden/admin_token".path;
  oidc = {
    enable = true;
    clientSecret = config.sops.secrets."vaultwarden/oidc_client_secret".path;
    clientSecretHash = config.sops.secrets."vaultwarden/oidc_client_secret_hash".path;
  };
};
```

## Configuration Options

> Common stack options (storage paths, proxy, metrics) are documented in [ARCHITECTURE.md](../../ARCHITECTURE.md#5-common-stack-options).

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `adminToken` | `path` | `None` | Path to the admin token secret file (ADMIN_TOKEN_FILE). |

## OIDC SSO Integration

This stack has built-in support for single sign-on (SSO) authentication using Authelia OIDC.
Enable it in your host's configuration under `hmStacks.vaultwarden.oidc.enable = true`.
For options and group definitions, refer to the [ARCHITECTURE.md OIDC section](../../ARCHITECTURE.md#6-oidc-sso-integration).

