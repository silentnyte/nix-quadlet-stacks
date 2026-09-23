# Vaultwarden Stack

Manages and secures user passwords

**Official Documentation & Config Instructions**: <https://github.com/dani-garcia/vaultwarden#features>

## Overview

This stack is configured using `hmStacks.vaultwarden` in your host's configurations.
For common configurations (directories, proxy, dashboard integration), see the [template stack README](../template/README.md).

## Example Hub-Side Configuration (`systems/<host>/stacks-vops.nix`)

Add the following code snippet to your machine's configuration to enable and configure the stack:

```nix
hmStacks.vaultwarden = {
  enable = true;
  imageVersion = "x.y.z"; # Replace with desired version tag
  port = "80";
  adminToken = config.sops.secrets."vaultwarden/admin_token".path;
  oidc = {
    enable = true;
    clientSecret = config.sops.secrets."vaultwarden/oidc_client_secret".path;
    clientSecretHash = config.sops.secrets."vaultwarden/oidc_client_secret_hash".path;
  };
};
```

## Configuration Options

The following options are specific to this stack (in addition to the common options defined in the template):

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `adminToken` | `path` | `None` | Path to the admin token secret file (ADMIN_TOKEN_FILE). |

## OIDC SSO Integration

This stack has built-in support for single sign-on (SSO) authentication using Authelia OIDC.
Enable it in your host's configuration under `hmStacks.vaultwarden.oidc.enable = true`.
For options and group definitions, refer to the [OIDC template section](../template/README.md#oidc-configuration).

