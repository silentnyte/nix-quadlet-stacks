# Immich Stack

Manages, organizes, and backs up photos

**Official Documentation & Config Instructions**: <https://immich.app/docs/>

## Overview

This stack is configured using `hmStacks.immich` in your host's configurations.
For common configurations (directories, proxy, dashboard integration), see the [template stack README](../template/README.md).

## Example Hub-Side Configuration (`systems/<host>/stacks-vops.nix`)

Add the following code snippet to your machine's configuration to enable and configure the stack:

```nix
hmStacks.immich = {
  enable = true;
  imageVersion = "x.y.z"; # Replace with desired version tag
  port = "2283";
  dbPassword = config.sops.secrets."immich/db_password".path;
  imageVersionDb = "alpine3.23";
  imageVersionRedisValkey = "alpine3.23";
  settings = {
      # settings
    };
  settingsFile = config.sops.secrets."immich/settings_file".path;
  oidc = {
    enable = true;
    clientSecret = config.sops.secrets."immich/oidc_client_secret".path;
    clientSecretHash = config.sops.secrets."immich/oidc_client_secret_hash".path;
  };
};
```

## Configuration Options

The following options are specific to this stack (in addition to the common options defined in the template):

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `dbPassword` | `path` | `None` | Path to a sensitive file (e.g., API key or cert) to be mounted into the container. |
| `imageVersionDb` | `str` | `"latest"` | The specific container image tag/version to deploy for database. |
| `imageVersionRedisValkey` | `str` | `stackCommon.imageVersionRedisValkey` | The specific container image tag/version to deploy for redis. |
| `settings` | `yaml settings` | `{}` | Structured configuration settings for Immich. These values are serialized to JSON and provided to the container. <https://docs.immich.app/install/config-file> |
| `settingsFile` | `path` | `None` |  |

## OIDC SSO Integration

This stack has built-in support for single sign-on (SSO) authentication using Authelia OIDC.
Enable it in your host's configuration under `hmStacks.immich.oidc.enable = true`.
For options and group definitions, refer to the [OIDC template section](../template/README.md#oidc-configuration).

