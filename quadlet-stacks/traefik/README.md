# Traefik Stack

Routes and load-balances HTTP networking traffic

**Official Documentation & Config Instructions**: <https://doc.traefik.io/traefik/>

## Overview

This stack is configured using `hmStacks.traefik` in your host's configurations.
For common configurations (directories, proxy, dashboard integration), see the [template stack README](../template/README.md).

## Example Hub-Side Configuration (`systems/<host>/stacks-vops.nix`)

Add the following code snippet to your machine's configuration to enable and configure the stack:

```nix
hmStacks.traefik = {
  enable = true;
  imageVersion = "x.y.z"; # Replace with desired version tag
  cfDnsApiToken = config.sops.secrets."traefik/cf_dns_api_token".path;
  domain = "example.com";
  dynamicConfig = {
      # settings
    };
  dynamicConfigExport = {
      # settings
    };
  edgeIngress = {
    caCertificates = config.sops.secrets."traefik/ca_certificates".path;
    enable = false;
    nodeAddresses = {
        # settings
      };
    proxyAuth = {
      enable = false;
      headerName = "X-Proxy-Signature";
      secret = "value";
    };
    services = {
      "entry-name" = {
        mode = "blocked";
        node = "value";
        port = 443;
        scheme = "https";
        subdomain = "‹name›";
      };
    };
  };
  extraDynamicConfig = {
      # settings
    };
  internalAllowedRanges = [ ];
  network = {
    name = "traefik-proxy";
    subnet = "10.0.1";
  };
  provider = "file";
  proxyValidation = {
    enable = false;
    headerName = "X-Proxy-Signature";
    secret = "value";
  };
  remoteExport = {
    enable = false;
  };
  settingsDynamicFile = {
      # settings
    };
  settingsEdgeIngressFile = {
      # settings
    };
  settingsTraefikFile = {
      # settings
    };
  trustedProxies = [ ];
};
```

## Configuration Options

The following options are specific to this stack (in addition to the common options defined in the template):

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `cfDnsApiToken` | `path` | `None` | Path to the Cloudflare DNS API token secret file (CF_DNS_API_TOKEN_FILE). |
| `domain` | `str` | `"example.com"` | Base domain for Traefik. <https://doc.traefik.io/traefik/routing/entrypoints/> |
| `dynamicConfig` | `YAML 1.1 value` | `None` | Dynamic configuration (raw attrset; used for build-time validation and file generation). <https://doc.traefik.io/traefik/reference/install-configuration/providers/docker/> |
| `dynamicConfigExport` | `attribute set` | `{ }` | Merged dynamic config from all traefik-ext enabled containers. |
| `edgeIngress.caCertificates` | `listOf path` | `[ ]` | List of internal CA certificate files to mount into Traefik and trust for upstream TLS verification. |
| `edgeIngress.enable` | `bool` | `false` | Whether to enable Edge Ingress routing for remote cluster services. |
| `edgeIngress.nodeAddresses` | `attrsOf str` | `{ }` | Static IP addresses (e.g. Tailscale mesh IPs) for each cluster node. |
| `edgeIngress.proxyAuth.enable` | `bool` | `false` | Enable HMAC-authenticated reverse proxy headers on outbound edge ingress requests. |
| `edgeIngress.proxyAuth.headerName` | `str` | `"X-Proxy-Signature"` | HTTP header name for HMAC reverse proxy authentication. |
| `edgeIngress.proxyAuth.secret` | `null or str` | `null` | HMAC secret or static authentication token value to inject in proxy headers. |
| `edgeIngress.services` | `attrsOf submodule` | `{ }` | Declarative list of remote services and their ingress exposure modes. |
| `edgeIngress.services.<name>.mode` | `one of "public", "private", "blocked"` | `"blocked"` | Access control mode: - "public": Exposed to WAN via public-chain (CrowdSec bouncer, rate limits, security headers). - "private": Restricted to VPN / LAN via private-chain (ipwhitelist-internal). - "blocked": Ingress disabled; no router or service generated on the edge proxy. |
| `edgeIngress.services.<name>.node` | `str` | `None` | Target node where the service runs (must exist in nodeAddresses). |
| `edgeIngress.services.<name>.port` | `port` | `443` | Remote port on the target node (default 443 for node-level Traefik). |
| `edgeIngress.services.<name>.scheme` | `one of "https", "http"` | `"https"` | Protocol scheme to use when proxying to the remote node. |
| `edgeIngress.services.<name>.subdomain` | `str` | `"‹name›"` | Subdomain prefix for this service (e.g. 'auth' -> 'auth.example.com'). |
| `extraDynamicConfig` | `attrsOf anything` | `{ }` | Extra dynamic configuration to merge cleanly with the default dynamicConfig. Useful for importing remote routes without wiping out natively defined middlewares. |
| `internalAllowedRanges` | `listOf str` | `[ "127.0.0.1/32" "::1/128" "172.16.0.0/12" "10.0.1.0/24" "10.0.10.0/24" "fd00:ci:10::/64" "10.0.100.0/24" "fd00:ci:100::/64" "100.64.0.0/10" "fd7a:115c:a1e0::/48" ]` | List of IP ranges allowed by the internal whitelist middleware (private-chain). |
| `network.name` | `str` | `"traefik-proxy"` | Network name for Podman bridge network. Will be used by the Traefik proxy |
| `network.subnet` | `str` | `"10.0.1"` | First 3 octets of the subnet for the podman traefik proxy network (e.g. '10.42.1'). |
| `provider` | `one of "docker", "file"` | `"file"` | How services are registered in Traefik. "file" (recommended): routes and services are generated directly into the dynamic config file. This disables the Docker provider and Podman socket exposure. "docker": routes are created via container labels (Docker provider via socket-proxy). |
| `proxyValidation.enable` | `bool` | `false` | Require HMAC/proxy secret header for proxied requests. |
| `proxyValidation.headerName` | `str` | `"X-Proxy-Signature"` | Header name for HMAC/proxy secret validation. |
| `proxyValidation.secret` | `null or str` | `null` | Expected HMAC secret or authentication token value. |
| `remoteExport.enable` | `bool` | `false` | Whether to enable Export Traefik static configurations even if Traefik is not running locally.. |
| `settingsDynamicFile` | `path` | `<derivation dynamic.yml>` | Generated dynamic configuration YAML file mounted into Traefik. Defaults to a file generated from `dynamicConfig`. Override with a raw file path to bypass Nix-based generation and validation. <https://doc.traefik.io/traefik/reference/routing-configuration/other-providers/file/> |
| `settingsEdgeIngressFile` | `path` | `<derivation 10-edge-ingress.yml>` | Generated dynamic configuration YAML file for edge ingress routes. |
| `settingsTraefikFile` | `YAML 1.1 value` | `None` | Structured configuration settings for Traefik. These values are serialized to YAML and provided to the container. <https://doc.traefik.io/traefik/reference/static-configuration/cli/> |
| `trustedProxies` | `null or (listOf str)` | `null` | List of trusted upstream proxy CIDRs for X-Forwarded-* headers. If null, forwarded headers trust is disabled on entrypoints. |

