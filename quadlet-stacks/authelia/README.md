# Authelia Stack

Provides Single Sign-On and user authentication

**Official Documentation & Config Instructions**: <https://www.authelia.com/integration/prologue/get-started/>

## Overview

This stack is configured using `hmStacks.authelia` in your host's configurations.
For common configurations (directories, proxy, dashboard integration), see the [template stack README](../template/README.md).

## Example Hub-Side Configuration (`systems/<host>/stacks-vops.nix`)

Add the following code snippet to your machine's configuration to enable and configure the stack:

```nix
hmStacks.authelia = {
  enable = true;
  imageVersion = "x.y.z"; # Replace with desired version tag
  encryptionKey = config.sops.secrets."authelia/encryption_key".path;
  imageVersionRedisValkey = "x.y.z"; # Replace with desired version tag
  jwtSecret = config.sops.secrets."authelia/jwt_secret".path;
  sessionProvider = "memory";
  sessionSecret = config.sops.secrets."authelia/session_secret".path;
  settings = {
      # settings
    };
  settingsFile = {
      # settings
    };
  oidc = {
    enable = true;
    clientSecret = config.sops.secrets."authelia/oidc_client_secret".path;
    clientSecretHash = config.sops.secrets."authelia/oidc_client_secret_hash".path;
  };
};
```

## Configuration Options

The following options are specific to this stack (in addition to the common options defined in the template):

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `encryptionKey` | `path` | `None` | Path to a sensitive file (e.g., API key or cert) to be mounted into the container. |
| `imageVersionRedisValkey` | `str` | - | The specific container image tag/version to deploy for redis. |
| `jwtSecret` | `path` | `None` | Path to a sensitive file (e.g., API key or cert) to be mounted into the container. |
| `sessionProvider` | `one of "memory", "redis"` | `"memory"` | Session provider for Authelia (memory or redis) |
| `sessionSecret` | `path` | `None` | Path to a sensitive file (e.g., API key or cert) to be mounted into the container. |
| `settings` | `YAML 1.1 value` | `{ }` | Structured configuration settings for Authelia. These values are merged and provided to the container via `settingsFile`. <https://github.com/authelia/authelia/blob/master/config.template.yml> |
| `settingsFile` | `path` | `<derivation configuration.yml>` | Generated configuration YAML file mounted into Authelia. |

## OIDC SSO Integration

This stack has built-in support for single sign-on (SSO) authentication using Authelia OIDC.
Enable it in your host's configuration under `hmStacks.authelia.oidc.enable = true`.
For options and group definitions, refer to the [OIDC template section](../template/README.md#oidc-configuration).

