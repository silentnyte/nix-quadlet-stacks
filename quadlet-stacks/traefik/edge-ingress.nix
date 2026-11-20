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

  resolveServiceName = name:
    if config.virtualisation.quadlet.containers ? "${name}-main"
    then config.virtualisation.quadlet.containers."${name}-main".traefik-ext.serviceName
    else if config.virtualisation.quadlet.containers ? ${name}
    then config.virtualisation.quadlet.containers.${name}.traefik-ext.serviceName
    else name;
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
              type = types.port;
              default = 443;
              description = "Remote port on the target node (default 443 for node-level Traefik).";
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
      description = ''
        Generated dynamic configuration YAML file for edge proxy validation routes.
      '';
      default = yaml.generate "15-proxy-validation.yml" {
        http.routers =
          mapAttrs' (name: svc: {
            name = "${name}-edge";
            value = {
              rule =
                "Host(`${svc.subdomain}.${cfg.domain}`)"
                + (optionalString (cfg.proxyValidation.edgeIP != null) " && ClientIP(`${cfg.proxyValidation.edgeIP}/32`)")
                + " && Header(`${cfg.proxyValidation.headerName}`, `{{ env \"EDGE_PROXY_SIGNATURE\" }}`)"
                + (optionalString (svc.extraRule != null) " && (${svc.extraRule})");
              service = resolveServiceName name;
              priority = 100;
              entryPoints = [
                "websecure"
                "websecure-internal"
              ];
              tls = {
                certResolver = "letsencrypt";
              };
              middlewares = [
                "public-ratelimit@file"
                "security-headers@file"
              ];
            };
          })
          cfg.proxyValidation.services;
      };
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
        ]
        ++ (mapAttrsToList (name: svc: {
            assertion = hasAttr svc.node cfg.edgeIngress.nodeAddresses;
            message = "Edge ingress service '${name}' specifies node '${svc.node}', but it does not exist in 'hmStacks.traefik.edgeIngress.nodeAddresses'.";
          })
          activeEdgeServices);

      virtualisation.quadlet.containers.${stack} = {
        stack-secrets = mkIf (cfg.edgeIngress.proxyAuth.enable && cfg.edgeIngress.proxyAuth.secret != null) {
          "edge_proxy_signature" = {
            source = cfg.edgeIngress.proxyAuth.secret;
            type = "env";
            target = "EDGE_PROXY_SIGNATURE";
          };
        };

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
          assertion = cfg.proxyValidation.secret != null;
          message = "The option 'hmStacks.traefik.proxyValidation.secret' must be specified when 'hmStacks.traefik.proxyValidation.enable' is true.";
        }
      ];

      virtualisation.quadlet.containers.${stack} = {
        stack-secrets = mkIf (cfg.proxyValidation.secret != null) {
          "edge_proxy_signature" = {
            source = cfg.proxyValidation.secret;
            type = "env";
            target = "EDGE_PROXY_SIGNATURE";
          };
        };

        stack-files =
          optional (cfg.proxyValidation.services != {})
          "${cfg.settingsProxyValidationFile}:${configDir}/conf.d/15-proxy-validation.yml:0400";
      };
    })
  ]);
}
