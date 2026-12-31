{
  lib,
  cfg,
  subdomain,
  ...
}: let
  # Dedicated mTLS edge ingress (:8443) trusts only proxyValidation.edgeIP;
  # web/websecure (:80/:443) trust cfg.trustedProxies (plus edgeIP only when non-mTLS proxyValidation shares :443)
  mtlsEdgeEnabled = cfg.proxyValidation.enable && cfg.proxyValidation.mtls.enable;
  edgeTrustedIPs = lib.optional (cfg.proxyValidation.enable && cfg.proxyValidation.edgeIP != null) "${cfg.proxyValidation.edgeIP}/32";
  webTrustedIPs = lib.unique (
    (lib.optionals (cfg.trustedProxies != null) cfg.trustedProxies)
    ++ (lib.optionals (!mtlsEdgeEnabled) edgeTrustedIPs)
  );

  mkRedirect = to:
    {
      address = ":80";
      http = {
        aliasHeadersStrategy = "delete";
        redirections = {
          entryPoint = {
            inherit to;
            scheme = "https";
          };
        };
      };
    }
    // lib.optionalAttrs (webTrustedIPs != []) {
      forwardedHeaders.trustedIPs = webTrustedIPs;
    };
  websecureBase = {
    asDefault = true;
    address = ":443";
    http = {
      aliasHeadersStrategy = "delete";
      tls =
        lib.optionalAttrs (cfg.acmeChallenge != "none") {
          certResolver = "letsencrypt";
        }
        // lib.optionalAttrs (cfg.acmeChallenge == "dns") {
          domains = [
            {
              main = cfg.domain;
              sans = [
                "*.${cfg.domain}"
                "*.${subdomain}"
              ];
            }
          ];
        };
    };
    transport.respondingTimeouts.readTimeout = "30m";
  };
  websecure =
    websecureBase
    // lib.optionalAttrs (webTrustedIPs != []) {
      forwardedHeaders.trustedIPs = webTrustedIPs;
    };
in
  {
    entryPoints =
      {
        # External entrypoints (socket activated)
        web = mkRedirect "websecure";

        # Used with Socket Activation
        inherit websecure;

        # Internal entrypoints (for container-to-container communication)
        web-internal = mkRedirect "websecure-internal";

        # Used with podman network internal connections
        websecure-internal = websecure;

        # API entrypoint for internal access (no TLS, no redirect)
        api-internal = {
          address = ":8082";
          http.aliasHeadersStrategy = "delete";
        };

        # Traefik internal/diagnostic entrypoint
        traefik = {
          http.aliasHeadersStrategy = "delete";
        };
      }
      // lib.optionalAttrs mtlsEdgeEnabled {
        # Dedicated mTLS entrypoint for inbound edge proxy traffic (keeps :443 untrusted for edge headers)
        websecure-edge =
          websecureBase
          // {
            address = ":${toString cfg.proxyValidation.mtls.port}";
          }
          // lib.optionalAttrs (edgeTrustedIPs != []) {
            forwardedHeaders.trustedIPs = edgeTrustedIPs;
          };
      };

    serversTransport = {
      # This is only needed if containers on the podman network are using self-signed certificates
      insecureSkipVerify = false;
    };

    api = {
      dashboard = true;
      # insecure = true; # Enables API on port 8080 for internal network access
    };

    providers =
      {
        file = {
          directory = "/etc/traefik/conf.d";
          watch = true;
        };
      }
      // lib.optionalAttrs (cfg.provider == "docker") {
        docker = {
          exposedByDefault = false;
          network = cfg.network.name;
          defaultRule = "Host(`{{ coalesce (index .Labels \"com.docker.compose.service\") (normalize .Name) }}.${cfg.domain}`)";
        };
      };

    # Enable ping endpoint for internal healthchecks
    ping = {};

    accessLog = {
      filePath = "/var/log/traefik/access.log";
      format = "json";
      bufferingSize = 100;

      filters = {
        statusCodes = ["200-599"];
      };

      fields = {
        defaultMode = "keep";
        headers = {
          defaultMode = "drop";
          names = {
            "User-Agent" = "keep";
            "X-Forwarded-Proto" = "keep";
            "Authorization" = "redact";
            "Cookie" = "redact";
            "Set-Cookie" = "redact";
          };
        };
      };
    };

    log = {
      format = "json";
      level = "INFO";
    };
  }
  // lib.optionalAttrs (cfg.acmeChallenge != "none") {
    certificatesResolvers = {
      letsencrypt = {
        acme =
          {
            email = cfg.adminUser.email;
            storage = "/letsencrypt/acme.json";
          }
          // lib.optionalAttrs (cfg.acmeChallenge == "dns") {
            dnsChallenge = {
              provider = lib.mkDefault "cloudflare";
              propagation = {
                delayBeforeChecks = lib.mkDefault "60s";
              };
              # Public resolvers required so split-horizon customDNS does not shadow SOA/TXT _acme-challenge records
              resolvers = lib.mkDefault [
                "9.9.9.9:53"
                "1.1.1.1:53"
              ];
            };
          }
          // lib.optionalAttrs (cfg.acmeChallenge == "http") {
            httpChallenge.entryPoint = "web";
          }
          // lib.optionalAttrs (cfg.acmeChallenge == "tls") {
            tlsChallenge = {};
          };
      };
    };
  }
