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
          description = "Enable HMAC-authenticated reverse proxy headers on outbound edge ingress requests.";
        };

        headerName = mkOption {
          type = types.str;
          default = "X-Proxy-Signature";
          description = "HTTP header name for HMAC reverse proxy authentication.";
        };

        secret = mkOption {
          type = types.nullOr types.str;
          default = null;
          description = "HMAC secret or static authentication token value to inject in proxy headers.";
        };
      };
    };

    settingsEdgeIngressFile = mkOption {
      type = types.path;
      description = ''
        Generated dynamic configuration YAML file for edge ingress routes.
      '';
      default = yaml.generate "10-edge-ingress.yml" (import ./settings-edge-ingress.nix {
        inherit lib cfg;
      });
    };
  };

  config = mkIf (cfg.enable && cfg.edgeIngress.enable) {
    assertions =
      mapAttrsToList (name: svc: {
        assertion = hasAttr svc.node cfg.edgeIngress.nodeAddresses;
        message = "Edge ingress service '${name}' specifies node '${svc.node}', but it does not exist in 'hmStacks.traefik.edgeIngress.nodeAddresses'.";
      })
      activeEdgeServices;

    virtualisation.quadlet.containers.${stack}.stack-files =
      [
        "${cfg.settingsEdgeIngressFile}:${configDir}/conf.d/10-edge-ingress.yml"
      ]
      ++ (map (p: "${p}:${configDir}/certs/${baseNameOf p}") cfg.edgeIngress.caCertificates);
  };
}
