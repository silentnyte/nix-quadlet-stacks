# Actual Budget Stack

Privacy-first personal finance app and sync server

**Official Documentation & Config Instructions**: <https://actualbudget.org/docs/install/docker>

## Additional Instructions & Links

Configuration docs: <https://actualbudget.org/docs/config/>
Authelia OIDC docs: <https://www.authelia.com/integration/openid-connect/clients/actual-budget/>
Actual Budget OAuth docs: <https://actualbudget.org/docs/config/oauth-auth/>

## Overview

This stack is configured using `hmStacks.actualbudget` in your host's configurations.
For common configurations (directories, proxy, dashboard integration), see the [template stack README](../template/README.md).

## Example Hub-Side Configuration (`systems/<host>/stacks-vops.nix`)

Add the following code snippet to your machine's configuration to enable and configure the stack:

```nix
hmStacks.actualbudget = {
  enable = true;
  imageVersion = "x.y.z"; # Replace with desired version tag
  settingsFile = {
      # settings
    };
  trustedProxies = "10.0.0.0/8,172.16.0.0/12,192.168.0.0/16,127.0.0.1";
  uploadFileSizeLimitMB = 20;
  oidc = {
    enable = true;
    clientSecret = config.sops.secrets."actualbudget/oidc_client_secret".path;
    clientSecretHash = config.sops.secrets."actualbudget/oidc_client_secret_hash".path;
  };
};
```

## Configuration Options

The following options are specific to this stack (in addition to the common options defined in the template):

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `settingsFile` | `null or JSON value` | `null` | Optional structured JSON configuration settings for Actual Budget. If provided, the file will be copied to the data directory via stack-files. |
| `trustedProxies` | `str` | `"10.0.0.0/8,172.16.0.0/12,192.168.0.0/16,127.0.0.1"` | Comma-separated list of IP addresses or CIDR blocks for trusted reverse proxies. |
| `uploadFileSizeLimitMB` | `signed integer` | `20` | Maximum size in megabytes for sync file uploads. |

## OIDC SSO Integration

This stack has built-in support for single sign-on (SSO) authentication using Authelia OIDC.
Enable it in your host's configuration under `hmStacks.actualbudget.oidc.enable = true`.
For options and group definitions, refer to the [OIDC template section](../template/README.md#oidc-configuration).

