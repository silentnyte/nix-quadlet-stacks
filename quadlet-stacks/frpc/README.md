# FRP Client Stack

Fast Reverse Proxy client for publishing local services and game servers to an frps server

**Official Documentation & Config Instructions**: <https://gofrp.org/>

## Overview

This stack is configured using `hmStacks.frpc` in your host's configurations.
For common configurations (directories, proxy, dashboard integration), see the [template stack README](../template/README.md).

## Example Hub-Side Configuration (`systems/<host>/stacks-vops.nix`)

Add the following code snippet to your machine's configuration to enable and configure the stack:

```nix
hmStacks.frpc = {
  enable = true;
  imageVersion = "x.y.z"; # Replace with desired version tag
  proxies = {
    "entry-name" = {
      localIP = "traefik";
      localPort = 25;
      type = "tcp";
    };
  };
  serverAddr = "value";
  serverPort = "7000";
  settingsFile = {
      # settings
    };
  tls = {
    enable = true;
  };
  token = config.sops.secrets."frpc/token".path;
  oidc = {
    enable = true;
    clientSecret = config.sops.secrets."frpc/oidc_client_secret".path;
    clientSecretHash = config.sops.secrets."frpc/oidc_client_secret_hash".path;
  };
};
```

## Configuration Options

The following options are specific to this stack (in addition to the common options defined in the template):

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `proxies` | `attrsOf submodule` | `{ }` | Map of proxy configurations to publish through frps. |
| `proxies.<name>.localIP` | `str` | `"traefik"` | Local IP address or hostname of the target service. |
| `proxies.<name>.localPort` | `signed integer` | `None` | Local port of the target service. |
| `proxies.<name>.type` | `one of "tcp", "udp", "http", "https", "tcpmux", "stcp", "sudp", "xtcp"` | `"tcp"` | Proxy protocol type. |
| `serverAddr` | `str` | `None` | Address of the remote frps server. |
| `serverPort` | `str` | `"7000"` | Port of the remote frps server. |
| `settingsFile` | `TOML value` | `None` | Structured configuration settings for FRP Client. These values are serialized to TOML and provided to the container. <https://gofrp.org/docs/reference/client-configures/> |
| `tls.enable` | `bool` | `true` | Whether to use TLS encryption when connecting to the frps server. |
| `token` | `null or path` | `null` | Path to the sops-managed pre-shared authentication token secret file. |

## OIDC SSO Integration

This stack has built-in support for single sign-on (SSO) authentication using Authelia OIDC.
Enable it in your host's configuration under `hmStacks.frpc.oidc.enable = true`.
For options and group definitions, refer to the [OIDC template section](../template/README.md#oidc-configuration).

