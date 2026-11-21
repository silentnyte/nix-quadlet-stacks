# Traefik Stack

Routes and load-balances HTTP networking traffic

**Official Documentation & Config Instructions**: <https://doc.traefik.io/traefik/>

## Example Configuration

*File: `systems/<host>/stacks-vops.nix`*

```nix
hmStacks.traefik = {
  enable = true;
  imageVersion = "x.y.z"; # Replace with desired version tag
  acmeChallenge = "dns";
  cfDnsApiToken = config.sops.secrets."traefik/cf_dns_api_token".path;
  domain = "example.com";
  dynamicConfig = {
      # settings
    };
  edgeIngress = {
    caCertificates = config.sops.secrets."traefik/ca_certificates".path;
    enable = false;
    mtls = {
      clientCert = config.sops.secrets."traefik/client_cert".path;
      clientKey = config.sops.secrets."traefik/client_key".path;
      enable = false;
    };
    nodeAddresses = {
        # settings
      };
    proxyAuth = {
      enable = false;
      headerName = "X-Proxy-Signature";
      secret = config.sops.secrets."traefik/secret".path;
    };
    services = {
      "entry-name" = {
        extraRule = "value";
        mode = "blocked";
        node = "value";
        port = 25;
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
    edgeIP = "value";
    enable = false;
    headerName = "X-Proxy-Signature";
    mtls = {
      caCert = config.sops.secrets."traefik/ca_cert".path;
      enable = false;
      port = 8443;
    };
    secret = config.sops.secrets."traefik/secret".path;
    services = {
      "entry-name" = {
        extraRule = "value";
        subdomain = "‹name›";
      };
    };
  };
  remoteExport = {
    enable = false;
  };
  settings = {
      # settings
    };
  settingsDynamicFile = {
      # settings
    };
  settingsProxyValidationFile = {
      # settings
    };
  trustedProxies = [ ];
};
```

## Configuration Options

> Common stack options (storage paths, proxy, metrics) are documented in [ARCHITECTURE.md](../../ARCHITECTURE.md#5-common-stack-options).

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `acmeChallenge` | `one of "dns", "http", "tls"` | `"dns"` | ACME challenge type for Let's Encrypt certificates: - "dns": Wildcard DNS-01 challenge via Cloudflare (`cfDnsApiToken` required). - "http": Per-host HTTP-01 challenge on the `web` entrypoint (:80). - "tls": Per-host TLS-ALPN-01 challenge on the `websecure` entrypoint (:443). |
| `cfDnsApiToken` | `null or path` | `null` | Path to the Cloudflare DNS API token secret file (CF_DNS_API_TOKEN_FILE). Required when `acmeChallenge = "dns"`. |
| `domain` | `str` | `"example.com"` | Base domain for Traefik. <https://doc.traefik.io/traefik/routing/entrypoints/> |
| `dynamicConfig` | `YAML 1.1 value` | `null` | Dynamic configuration (raw attrset; used for build-time validation and file generation). <https://doc.traefik.io/traefik/reference/install-configuration/providers/docker/> |
| `edgeIngress.caCertificates` | `listOf path` | `[ ]` | List of internal CA certificate files to mount into Traefik and trust for upstream TLS verification. |
| `edgeIngress.enable` | `bool` | `false` | Whether to enable Edge Ingress routing for remote cluster services. |
| `edgeIngress.mtls.clientCert` | `null or path` | `null` | Path to the sops-managed PEM client certificate presented by the edge proxy. |
| `edgeIngress.mtls.clientKey` | `null or path` | `null` | Path to the sops-managed PEM private key for the edge proxy client certificate. |
| `edgeIngress.mtls.enable` | `bool` | `false` | Whether to enable mTLS client certificate authentication for outbound edge ingress requests. |
| `edgeIngress.nodeAddresses` | `attrsOf str` | `{ }` | Static IP addresses (e.g. Tailscale mesh IPs) for each cluster node. |
| `edgeIngress.proxyAuth.enable` | `bool` | `false` | Enable static shared proxy secret headers on outbound edge ingress requests. |
| `edgeIngress.proxyAuth.headerName` | `str` | `"X-Proxy-Signature"` | HTTP header name for static shared proxy secret authentication. |
| `edgeIngress.proxyAuth.secret` | `null or path` | `null` | Path to the sops-managed secret file containing the proxy signature. |
| `edgeIngress.services` | `attrsOf submodule` | `{ }` | Declarative list of remote services and their ingress exposure modes. |
| `edgeIngress.services.<name>.extraRule` | `null or str` | `null` | Additional router rule condition appended with && (e.g. 'PathPrefix(`/loki/api/v1/push`) \|\| Path(`/ready`)'). |
| `edgeIngress.services.<name>.mode` | `one of "public", "private", "blocked"` | `"blocked"` | Access control mode: - "public": Exposed to WAN via public-chain (CrowdSec bouncer, rate limits, security headers). - "private": Restricted to VPN / LAN via private-chain (ipwhitelist-internal). - "blocked": Ingress disabled; no router or service generated on the edge proxy. |
| `edgeIngress.services.<name>.node` | `str` | `None` | Target node where the service runs (must exist in nodeAddresses). |
| `edgeIngress.services.<name>.port` | `port` | `null` | Remote port on the target node (defaults to 8443 when mTLS is enabled, otherwise 443). |
| `edgeIngress.services.<name>.scheme` | `one of "https", "http"` | `"https"` | Protocol scheme to use when proxying to the remote node. |
| `edgeIngress.services.<name>.subdomain` | `str` | `"‹name›"` | Subdomain prefix for this service (e.g. 'auth' -> 'auth.example.com'). |
| `extraDynamicConfig` | `attrsOf anything` | `{ }` | Extra dynamic configuration to merge cleanly with the default dynamicConfig. Useful for importing remote routes without wiping out natively defined middlewares. |
| `internalAllowedRanges` | `listOf str` | `[ "127.0.0.1/32" "::1/128" "172.16.0.0/12" "10.0.1.0/24" "10.0.10.0/24" "fd00:ci:10::/64" "10.0.100.0/24" "fd00:ci:100::/64" ]` | List of IP ranges allowed by the internal whitelist middleware (private-chain). |
| `network.name` | `str` | `"traefik-proxy"` | Network name for Podman bridge network. Will be used by the Traefik proxy |
| `network.subnet` | `str` | `"10.0.1"` | First 3 octets of the subnet for the podman traefik proxy network (e.g. '10.42.1'). |
| `provider` | `one of "docker", "file"` | `"file"` | How services are registered in Traefik. "file" (recommended): routes and services are generated directly into the dynamic config file. This disables the Docker provider and Podman socket exposure. "docker": routes are created via container labels (Docker provider via socket-proxy). |
| `proxyValidation.edgeIP` | `null or str` | `null` | IP address of the upstream edge proxy node (matched via ClientIP(`<edgeIP>/32`)). |
| `proxyValidation.enable` | `bool` | `false` | Generate high-priority edge proxy validation routers for inbound requests from the edge node. |
| `proxyValidation.headerName` | `str` | `"X-Proxy-Signature"` | Header name for static shared proxy secret validation. |
| `proxyValidation.mtls.caCert` | `null or path` | `null` | Path to the sops-managed PEM CA certificate used to verify the edge proxy client certificate. |
| `proxyValidation.mtls.enable` | `bool` | `false` | Whether to enable mTLS client certificate verification for inbound edge proxy requests. |
| `proxyValidation.mtls.port` | `port` | `8443` | Dedicated mTLS entrypoint port for inbound edge proxy traffic. |
| `proxyValidation.secret` | `null or path` | `null` | Path to the sops-managed secret file containing the expected proxy signature. |
| `proxyValidation.services` | `attrsOf submodule` | `{ }` | Declarative list of local services allowed to receive validated edge proxy traffic. |
| `proxyValidation.services.<name>.extraRule` | `null or str` | `null` | Additional router rule condition appended with && (e.g. 'PathPrefix(`/loki/api/v1/push`) \|\| Path(`/ready`)'). |
| `proxyValidation.services.<name>.subdomain` | `str` | `"‹name›"` | Subdomain prefix for this service (e.g. 'auth' -> 'auth.example.com'). |
| `remoteExport.enable` | `bool` | `false` | Whether to enable Export Traefik static configurations even if Traefik is not running locally.. |
| `settings` | `path or YAML 1.1 value` | `{ }` | Structured static configuration settings for Traefik. Serialized to YAML and mounted via `stack-files`. Override with a custom path to supply an external file. <https://doc.traefik.io/traefik/reference/static-configuration/cli/> |
| `settingsDynamicFile` | `path` | `<derivation dynamic.yml>` | Generated dynamic configuration YAML file mounted into Traefik. Defaults to a file generated from `dynamicConfig`. Override with a raw file path to bypass Nix-based generation and validation. <https://doc.traefik.io/traefik/reference/routing-configuration/other-providers/file/> |
| `settingsProxyValidationFile` | `path` | `<derivation 15-proxy-validation.yml>` | Generated dynamic configuration YAML file for edge proxy validation routes. |
| `trustedProxies` | `null or (listOf str)` | `null` | List of trusted upstream proxy CIDRs for `X-Forwarded-*` headers. If `null`, forwarded header trust is disabled on entrypoints. Security trade-off: trusting an edge proxy lets downstream apps (e.g. Authelia regulation and CrowdSec) observe real client IPs, while `ipAllowList` (`private-chain`) and `ClientIP()` still match the TCP peer address and remain non-bypassable. However, a compromised trusted proxy can forge `X-Forwarded-For` to evade bans or frame other IPs. |

