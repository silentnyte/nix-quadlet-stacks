# FRP Server Stack

Fast Reverse Proxy server for exposing internal services and game ports

**Official Documentation & Config Instructions**: <https://gofrp.org/>

## Overview

This stack is configured using `hmStacks.frps` in your host's configurations.
For common configurations (directories, proxy, dashboard integration), see the [template stack README](../template/README.md).

## Example Hub-Side Configuration (`systems/<host>/stacks-vops.nix`)

Add the following code snippet to your machine's configuration to enable and configure the stack:

```nix
hmStacks.frps = {
  enable = true;
  imageVersion = "x.y.z"; # Replace with desired version tag
  port = "7000";
  additionalPublishPorts = [ ];
  addr = "127.0.0.1";
  adminPassword = "value";
  allowPorts = [ ];
  audience = "value";
  domains = [ ];
  entryPoints = [ ];
  force = true;
  issuer = "value";
  publishPorts = [ ];
  routesFile = "value";
  serverAddress = "value";
  settingsFile = {
    # settings
  };
  skipExpiryCheck = false;
  skipIssuerCheck = false;
  token = "value";
  useHostNetwork = false;
  vhostHTTPPort = 8080;
  vhostHTTPSPort = 8080;
};
```

## Configuration Options

The following options are specific to this stack (in addition to the common options defined in the template):

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `additionalPublishPorts` | `listOf str` | `[]` | Additional host:container ports to publish, appended to publishPorts. |
| `addr` | `str` | `"127.0.0.1"` | Listen address for the admin dashboard (bind to 127.0.0.1 for security). |
| `adminPassword` | `nullOr path` | `None` | Path to a sensitive file (e.g., API key or cert) to be mounted into the container. |
| `allowPorts` | `listOf (attrsOf int)` | `[]` | Whitelist of allowed client remote ports to prevent unauthorized port bindings. |
| `audience` | `str` | `if stackCommon.authUrl != null then stackCommon.authUrl else ""` | Audience that the OIDC token should contain. If empty, audience verification is skipped. |
| `domains` | `listOf str` | `[]` | List of domain names to route through Traefik TCP passthrough to FRPS. |
| `entryPoints` | `listOf str` | `["websecure"]` | Traefik entrypoints to bind the TCP passthrough router to. |
| `force` | `bool` | `true` | Whether to enforce TLS encryption for all incoming client connections. |
| `issuer` | `str` | `if stackCommon.authUrl != null then stackCommon.authUrl else ""` | OIDC issuer URL to verify tokens against. |
| `publishPorts` | `listOf str` | `["${cfg.port}:${cfg.port}"] ++ optional (cfg.vhostHTTPPort != null) "${toString cfg.vhostHTTPPort}:${toString cfg.vhostHTTPPort}" ++ optional (cfg.vhostHTTPSPort != null) "${toString cfg.vhostHTTPSPort}:${toString cfg.vhostHTTPSPort}" ++ cfg.additionalPublishPorts` | List of ports to publish from the container to the host in bridge mode. |
| `routesFile` | `package` | `let rule = concatMapStringsSep " \|\| " (d: "HostSNI(\`${d}\`)") cfg.traefikPassthrough.domains` | Generated Traefik TCP passthrough routing YAML file for FRPS. |
| `serverAddress` | `str` | `if cfg.useHostNetwork then "host.containers.internal" else "frps"` | IP or hostname of the FRPS service reachable by Traefik. |
| `settingsFile` | `yaml settings` | `None` | Structured configuration settings for FRP Server. These values are serialized to TOML and provided to the container. <https://gofrp.org/docs/reference/server-configures/> |
| `skipExpiryCheck` | `bool` | `false` | Whether to skip checking if the OIDC token is expired. |
| `skipIssuerCheck` | `bool` | `false` | Whether to skip checking if the OIDC token's issuer matches. |
| `token` | `nullOr path` | `null` | Path to the sops-managed pre-shared authentication token secret file. |
| `useHostNetwork` | `bool` | `false` | Whether to run frps using host networking to allow dynamic binding of game/web ports. |
| `vhostHTTPPort` | `nullOr port` | `null` | Port to listen on for HTTP vhost requests. |
| `vhostHTTPSPort` | `nullOr port` | `null` | Port to listen on for HTTPS vhost requests. |

