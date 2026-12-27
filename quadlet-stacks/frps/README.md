# FRP Server Stack

Fast Reverse Proxy server for exposing internal services and game ports

**Official Documentation & Config Instructions**: <https://gofrp.org/>

## Example Configuration

*File: `systems/<host>/stacks-vops.nix`*

```nix
hmStacks.frps = {
  enable = true;
  imageVersion = "x.y.z"; # Replace with desired version tag
  port = "7000";
  additionalPublishPorts = [ ];
  allowPorts = [ ];
  oidc = {
    audience = "https://auth.example.com";
    enable = false;
    issuer = "https://auth.example.com";
    skipExpiryCheck = false;
    skipIssuerCheck = false;
  };
  publishPorts = [ ];
  settings = {
      # settings
    };
  tls = {
    force = true;
  };
  token = config.sops.secrets."frps/token".path;
  traefikPassthrough = {
    domains = [ ];
    enable = false;
    entryPoints = [ ];
    serverAddress = "frps";
  };
  useHostNetwork = false;
  vhostHTTPPort = 25;
  vhostHTTPSPort = 25;
  webServer = {
    addr = "127.0.0.1";
    adminPassword = config.sops.secrets."frps/admin_password".path;
    adminUser = {
      displayName = "value";
      email = "admin@example.com";
      userName = "admin";
    };
    enable = false;
    port = 7500;
  };
};
```

## Configuration Options

> Common stack options (storage paths, proxy, metrics) are documented in [ARCHITECTURE.md](../../ARCHITECTURE.md#5-common-stack-options).

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `additionalPublishPorts` | `listOf str` | `[ ]` | Additional host:container ports to publish, appended to publishPorts. |
| `allowPorts` | `listOf attrsOf signed integer` | `[ ]` | Whitelist of allowed client remote ports to prevent unauthorized port bindings. |
| `oidc.audience` | `str` | `"https://auth.example.com"` | Audience that the OIDC token should contain. If empty, audience verification is skipped. |
| `oidc.enable` | `bool` | `false` | Whether to use OIDC authentication instead of token. |
| `oidc.issuer` | `str` | `"https://auth.example.com"` | OIDC issuer URL to verify tokens against. |
| `oidc.skipExpiryCheck` | `bool` | `false` | Whether to skip checking if the OIDC token is expired. |
| `oidc.skipIssuerCheck` | `bool` | `false` | Whether to skip checking if the OIDC token's issuer matches. |
| `publishPorts` | `listOf str` | `[ "7000:7000" ]` | List of ports to publish from the container to the host in bridge mode. |
| `settings` | `path or TOML value` | `{ }` | Structured configuration settings for FRP Server. Serialized to TOML and mounted via `stack-files`. Override with a custom path to supply an external file. <https://gofrp.org/docs/reference/server-configures/> |
| `tls.force` | `bool` | `true` | Whether to enforce TLS encryption for all incoming client connections. |
| `token` | `null or path` | `null` | Path to the sops-managed pre-shared authentication token secret file. |
| `traefikPassthrough.domains` | `listOf str` | `[ ]` | List of domain names to route through Traefik TCP passthrough to FRPS. |
| `traefikPassthrough.enable` | `bool` | `false` | Whether to configure Traefik TCP SNI passthrough to FRPS. |
| `traefikPassthrough.entryPoints` | `listOf str` | `[ "websecure" ]` | Traefik entrypoints to bind the TCP passthrough router to. |
| `traefikPassthrough.serverAddress` | `str` | `"frps"` | IP or hostname of the FRPS service reachable by Traefik. |
| `useHostNetwork` | `bool` | `false` | Whether to run frps using host networking to allow dynamic binding of game/web ports. |
| `vhostHTTPPort` | `port` | `null` | Port to listen on for HTTP vhost requests. |
| `vhostHTTPSPort` | `port` | `null` | Port to listen on for HTTPS vhost requests. |
| `webServer.addr` | `str` | `"127.0.0.1"` | Listen address for the admin dashboard (bind to 127.0.0.1 for security). |
| `webServer.adminPassword` | `null or path` | `null` | Path to a sensitive file (e.g., API key or cert) to be mounted into the container. |
| `webServer.adminUser` | `submodule` | `{ }` | The administrative user record for the admin dashboard. |
| `webServer.adminUser.displayName` | `null or str` | `null` | Optional human-readable display name. |
| `webServer.adminUser.email` | `str` | `"admin@example.com"` | Email address for account setup, notifications, or TLS certificates. |
| `webServer.adminUser.userName` | `str` | `"admin"` | Login username. |
| `webServer.enable` | `bool` | `false` | Whether to enable the frps administrative web dashboard. |
| `webServer.port` | `signed integer` | `7500` | Listen port for the admin dashboard. |

