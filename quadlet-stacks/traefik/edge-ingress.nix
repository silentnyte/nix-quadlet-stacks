{
  config,
  lib,
  pkgs,
  stackCommon,
  ...
}:
with lib; let
  stack = "traefik";
  cfg = config.hmStacks.${stack};
  configDir = "${stackCommon.stacksConfigDir}/${stack}";
  yaml = pkgs.formats.yaml {};
  activeEdgeServices = filterAttrs (_name: svc: svc.mode != "blocked") cfg.edgeIngress.services;

  proxyAuthFile = yaml.generate "15-proxy-auth.yml" {
    http.middlewares.edge-proxy-auth.headers.customRequestHeaders = {
      ${cfg.edgeIngress.proxyAuth.headerName} = ''{{ env "EDGE_PROXY_SIGNATURE" }}'';
    };
  };

  resolveContainer = name:
    config.virtualisation.quadlet.containers."${name}-main"
    or (config.virtualisation.quadlet.containers.${name} or null);

  resolveServiceName = name: let
    c = resolveContainer name;
  in
    if c != null
    then c.traefik-ext.serviceName
    else name;

  normalizeMiddleware = m:
    if strings.hasInfix "@" m
    then m
    else "${m}@file";

  # Preserve per-container middlewares (e.g., authelia ForwardAuth) on edge routers while
  # bypassing private-chain (edge traffic arrives from vps over Tailscale, outside internalAllowedRanges)
  resolveEdgeMiddlewares = name: let
    c = resolveContainer name;
    extra =
      if c != null && (c.traefik-ext.enable or false)
      then map normalizeMiddleware c.traefik-ext.extraMiddleware
      else [];
  in
    unique (extra
      ++ [
        "public-ratelimit@file"
        "security-headers@file"
      ]);
in {
  options.hmStacks.${stack} = {
    edgeIngress = {
      enable = mkEnableOption "Edge Ingress routing for remote cluster services";

      nodeAddresses = mkOption {
        type = types.attrsOf types.str;
        default = {};
        example = {
          vps = "100.64.0.1";
          m1s = "100.64.0.2";
          nixos-pveVM = "100.64.0.3";
        };
        description = "Static IP addresses (e.g. Tailscale mesh IPs) for each cluster node.";
      };

      services = mkOption {
        type = types.attrsOf (types.submodule ({name, ...}: {
          options = {
            node = mkOption {
              type = types.str;
              description = "Target node where the service runs (must exist in nodeAddresses).";
            };
            subdomain = mkOption {
              type = types.str;
              default = name;
              description = "Subdomain prefix for this service (e.g. 'auth' -> 'auth.example.com').";
            };
            port = mkOption {
              type = types.nullOr types.port;
              default = null;
              description = "Remote port on the target node (defaults to 8443 when mTLS is enabled, otherwise 443).";
            };
            scheme = mkOption {
              type = types.enum ["https" "http"];
              default = "https";
              description = "Protocol scheme to use when proxying to the remote node.";
            };
            mode = mkOption {
              type = types.enum ["public" "private" "blocked"];
              default = "blocked";
              description = ''
                Access control mode:
                - "public": Exposed to WAN via public-chain (CrowdSec bouncer, rate limits, security headers).
                - "private": Restricted to VPN / LAN via private-chain (ipwhitelist-internal).
                - "blocked": Ingress disabled; no router or service generated on the edge proxy.
              '';
            };
            extraRule = mkOption {
              type = types.nullOr types.str;
              default = null;
              description = "Additional router rule condition appended with && (e.g. 'PathPrefix(`/loki/api/v1/push`) || Path(`/ready`)').";
            };
          };
        }));
        default = {};
        description = "Declarative list of remote services and their ingress exposure modes.";
      };

      caCertificates = mkOption {
        type = types.listOf types.path;
        default = [];
        description = "List of internal CA certificate files to mount into Traefik and trust for upstream TLS verification.";
      };

      mtls = {
        enable = mkEnableOption "mTLS client certificate authentication for outbound edge ingress requests";

        clientCert = mkOption {
          type = types.nullOr types.path;
          default = null;
          example = config.sops.secrets."${stack}/edge_mtls_cert".path;
          description = "Path to the sops-managed PEM client certificate presented by the edge proxy.";
        };

        clientKey = mkOption {
          type = types.nullOr types.path;
          default = null;
          example = config.sops.secrets."${stack}/edge_mtls_key".path;
          description = "Path to the sops-managed PEM private key for the edge proxy client certificate.";
        };
      };

      proxyAuth = {
        enable = mkOption {
          type = types.bool;
          default = false;
          description = "Enable static shared proxy secret headers on outbound edge ingress requests.";
        };

        headerName = mkOption {
          type = types.str;
          default = "X-Proxy-Signature";
          description = "HTTP header name for static shared proxy secret authentication.";
        };

        secret = mkOption {
          type = types.nullOr types.path;
          default = null;
          example = config.sops.secrets."${stack}/edge_proxy_signature".path;
          description = "Path to the sops-managed secret file containing the proxy signature.";
        };
      };
    };

    settingsEdgeIngressFile = mkOption {
      type = types.path;
      readOnly = true;
      visible = false;
      description = ''
        Generated dynamic configuration YAML file for edge ingress routes.
      '';
      default = yaml.generate "10-edge-ingress.yml" (import ./settings-edge-ingress.nix {
        inherit lib cfg;
      });
    };

    proxyValidation = {
      enable = mkOption {
        type = types.bool;
        default = false;
        description = "Generate high-priority edge proxy validation routers for inbound requests from the edge node.";
      };

      mtls = {
        enable = mkEnableOption "mTLS client certificate verification for inbound edge proxy requests";

        caCert = mkOption {
          type = types.nullOr types.path;
          default = null;
          example = config.sops.secrets."${stack}/edge_mtls_ca".path;
          description = "Path to the sops-managed PEM CA certificate used to verify the edge proxy client certificate.";
        };

        port = mkOption {
          type = types.port;
          default = 8443;
          description = "Dedicated mTLS entrypoint port for inbound edge proxy traffic.";
        };
      };

      headerName = mkOption {
        type = types.str;
        default = "X-Proxy-Signature";
        description = "Header name for static shared proxy secret validation.";
      };

      secret = mkOption {
        type = types.nullOr types.path;
        default = null;
        example = config.sops.secrets."${stack}/edge_proxy_signature".path;
        description = "Path to the sops-managed secret file containing the expected proxy signature.";
      };

      edgeIP = mkOption {
        type = types.nullOr types.str;
        default = null;
        example = "192.0.2.1";
        description = "IP address of the upstream edge proxy node (matched via ClientIP(`<edgeIP>/32`)).";
      };

      services = mkOption {
        type = types.attrsOf (types.submodule ({name, ...}: {
          options = {
            subdomain = mkOption {
              type = types.str;
              default = name;
              description = "Subdomain prefix for this service (e.g. 'auth' -> 'auth.example.com').";
            };
            extraRule = mkOption {
              type = types.nullOr types.str;
              default = null;
              description = "Additional router rule condition appended with && (e.g. 'PathPrefix(`/loki/api/v1/push`) || Path(`/ready`)').";
            };
          };
        }));
        default = {};
        description = "Declarative list of local services allowed to receive validated edge proxy traffic.";
      };
    };

    settingsProxyValidationFile = mkOption {
      type = types.path;
      readOnly = true;
      visible = false;
      description = ''
        Generated dynamic configuration YAML file for edge proxy validation routes.
      '';
      default = yaml.generate "15-proxy-validation.yml" (
        {
          http.routers =
            mapAttrs' (name: svc: {
              name = "${name}-edge";
              value = {
                rule =
                  "Host(`${svc.subdomain}.${cfg.domain}`)"
                  + (optionalString (cfg.proxyValidation.edgeIP != null) " && ClientIP(`${cfg.proxyValidation.edgeIP}/32`)")
                  + (optionalString (!cfg.proxyValidation.mtls.enable) " && Header(`${cfg.proxyValidation.headerName}`, `{{ env \"EDGE_PROXY_SIGNATURE\" }}`)")
                  + (optionalString (svc.extraRule != null) " && (${svc.extraRule})");
                service = resolveServiceName name;
                priority = 100;
                entryPoints =
                  if cfg.proxyValidation.mtls.enable
                  then ["websecure-edge"]
                  else [
                    "websecure"
                    "websecure-internal"
                  ];
                tls =
                  {
                    certResolver = "letsencrypt";
                  }
                  // optionalAttrs cfg.proxyValidation.mtls.enable {
                    options = "edge-mtls@file";
                  };
                middlewares = resolveEdgeMiddlewares name;
              };
            })
            cfg.proxyValidation.services;
        }
        // optionalAttrs cfg.proxyValidation.mtls.enable {
          tls.options.edge-mtls.clientAuth = {
            caFiles = ["/run/secrets/edge_mtls_ca"];
            clientAuthType = "RequireAndVerifyClientCert";
          };
        }
      );
    };
  };

  config = mkIf cfg.enable (mkMerge [
    (mkIf cfg.edgeIngress.enable {
      assertions =
        [
          {
            assertion = !cfg.edgeIngress.proxyAuth.enable || cfg.edgeIngress.proxyAuth.secret != null;
            message = "The option 'hmStacks.traefik.edgeIngress.proxyAuth.secret' must be specified when 'hmStacks.traefik.edgeIngress.proxyAuth.enable' is true.";
          }
          {
            assertion = !cfg.edgeIngress.mtls.enable || (cfg.edgeIngress.mtls.clientCert != null && cfg.edgeIngress.mtls.clientKey != null);
            message = "Both 'hmStacks.traefik.edgeIngress.mtls.clientCert' and 'clientKey' must be specified when 'hmStacks.traefik.edgeIngress.mtls.enable' is true.";
          }
        ]
        ++ (mapAttrsToList (name: svc: {
            assertion = hasAttr svc.node cfg.edgeIngress.nodeAddresses;
            message = "Edge ingress service '${name}' specifies node '${svc.node}', but it does not exist in 'hmStacks.traefik.edgeIngress.nodeAddresses'.";
          })
          activeEdgeServices);

      virtualisation.quadlet.containers.${stack} = {
        stack-secrets = mkMerge [
          (mkIf (cfg.edgeIngress.proxyAuth.enable && cfg.edgeIngress.proxyAuth.secret != null) {
            "edge_proxy_signature" = {
              source = cfg.edgeIngress.proxyAuth.secret;
              type = "env";
              target = "EDGE_PROXY_SIGNATURE";
            };
          })
          (mkIf cfg.edgeIngress.mtls.enable {
            "edge_mtls_cert" = {
              source = cfg.edgeIngress.mtls.clientCert;
            };
            "edge_mtls_key" = {
              source = cfg.edgeIngress.mtls.clientKey;
            };
          })
        ];

        stack-files =
          [
            "${cfg.settingsEdgeIngressFile}:${configDir}/conf.d/10-edge-ingress.yml"
          ]
          ++ (map (p: "${p}:${configDir}/certs/${baseNameOf p}") cfg.edgeIngress.caCertificates)
          ++ (optional (cfg.edgeIngress.proxyAuth.enable && cfg.edgeIngress.proxyAuth.secret != null)
            "${proxyAuthFile}:${configDir}/conf.d/15-proxy-auth.yml:0400");
      };
    })

    (mkIf cfg.proxyValidation.enable {
      assertions = [
        {
          assertion = cfg.proxyValidation.mtls.enable || cfg.proxyValidation.secret != null;
          message = "The option 'hmStacks.traefik.proxyValidation.secret' must be specified when 'hmStacks.traefik.proxyValidation.enable' is true without mTLS.";
        }
        {
          assertion = !cfg.proxyValidation.mtls.enable || cfg.proxyValidation.mtls.caCert != null;
          message = "The option 'hmStacks.traefik.proxyValidation.mtls.caCert' must be specified when 'hmStacks.traefik.proxyValidation.mtls.enable' is true.";
        }
      ];

      virtualisation.quadlet.containers.${stack} = {
        stack-secrets = mkMerge [
          (mkIf (!cfg.proxyValidation.mtls.enable && cfg.proxyValidation.secret != null) {
            "edge_proxy_signature" = {
              source = cfg.proxyValidation.secret;
              type = "env";
              target = "EDGE_PROXY_SIGNATURE";
            };
          })
          (mkIf cfg.proxyValidation.mtls.enable {
            "edge_mtls_ca" = {
              source = cfg.proxyValidation.mtls.caCert;
            };
          })
        ];

        stack-files =
          optional (cfg.proxyValidation.services != {})
          "${cfg.settingsProxyValidationFile}:${configDir}/conf.d/15-proxy-validation.yml:0400";

        stack-sockets = mkIf cfg.proxyValidation.mtls.enable [
          {
            port = cfg.proxyValidation.mtls.port;
            fileDescriptorName = "websecure-edge";
          }
        ];
      };
    })
  ]);
}
