# FRP Client Stack

Fast Reverse Proxy client for publishing local services and game servers to an frps server

**Official Documentation & Config Instructions**: <https://gofrp.org/>

## Example Configuration

*File: `systems/<host>/stacks-vops.nix`*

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
  settings = {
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

> Common stack options (storage paths, proxy, metrics) are documented in [ARCHITECTURE.md](../../ARCHITECTURE.md#5-common-stack-options).

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `proxies` | `attrsOf submodule` | `{ }` | Map of proxy configurations to publish through frps. |
| `proxies.<name>.localIP` | `str` | `"traefik"` | Local IP address or hostname of the target service. |
| `proxies.<name>.localPort` | `signed integer` | `None` | Local port of the target service. |
| `proxies.<name>.type` | `one of "tcp", "udp", "http", "https", "tcpmux", "stcp", "sudp", "xtcp"` | `"tcp"` | Proxy protocol type. |
| `serverAddr` | `str` | `None` | Address of the remote frps server. |
| `serverPort` | `str` | `"7000"` | Port of the remote frps server. |
| `settings` | `path or TOML value` | `{ }` | Structured configuration settings for FRP Client. Serialized to TOML and mounted via `stack-files`. Override with a custom path to supply an external file. <https://gofrp.org/docs/reference/client-configures/> |
| `tls.enable` | `bool` | `true` | Whether to use TLS encryption when connecting to the frps server. |
| `token` | `null or path` | `null` | Path to the sops-managed pre-shared authentication token secret file. |

## OIDC SSO Integration

This stack has built-in support for single sign-on (SSO) authentication using Authelia OIDC.
Enable it in your host's configuration under `hmStacks.frpc.oidc.enable = true`.
For options and group definitions, refer to the [ARCHITECTURE.md OIDC section](../../ARCHITECTURE.md#6-oidc-sso-integration).

