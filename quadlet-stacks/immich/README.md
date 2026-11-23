# Immich Stack

Manages, organizes, and backs up photos

**Official Documentation & Config Instructions**: <https://immich.app/docs/>

## Example Configuration

*File: `systems/<host>/stacks-vops.nix`*

```nix
hmStacks.immich = {
  enable = true;
  imageVersion = "x.y.z"; # Replace with desired version tag
  dbPassword = config.sops.secrets."immich/db_password".path;
  imageVersionDb = "x.y.z"; # Replace with desired version tag
  imageVersionRedisValkey = "x.y.z"; # Replace with desired version tag
  settings = {
      # settings
    };
  oidc = {
    enable = true;
    clientSecret = config.sops.secrets."immich/oidc_client_secret".path;
    clientSecretHash = config.sops.secrets."immich/oidc_client_secret_hash".path;
  };
};
```

## Configuration Options

> Common stack options (storage paths, proxy, metrics) are documented in [ARCHITECTURE.md](../../ARCHITECTURE.md#5-common-stack-options).

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `dbPassword` | `path` | `None` | Path to a sensitive file (e.g., API key or cert) to be mounted into the container. |
| `imageVersionDb` | `str` | - | The specific container image tag/version to deploy for database. |
| `imageVersionRedisValkey` | `str` | - | The specific container image tag/version to deploy for redis. |
| `settings` | `path or JSON value` | `{ }` | Structured configuration settings for Immich. Serialized to JSON, rendered at startup via gomplate, and mounted via `stack-files`. Override with a custom path to supply an external template file. <https://docs.immich.app/install/config-file> |

## OIDC SSO Integration

This stack has built-in support for single sign-on (SSO) authentication using Authelia OIDC.
Enable it in your host's configuration under `hmStacks.immich.oidc.enable = true`.
For options and group definitions, refer to the [ARCHITECTURE.md OIDC section](../../ARCHITECTURE.md#6-oidc-sso-integration).

