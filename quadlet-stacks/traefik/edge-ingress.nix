{
  config,
  lib,
  pkgs,
  stackCommon,
  systemsConfig,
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
        default = {
          vps = systemsConfig.vps.tsIP;
          m1s = systemsConfig.m1s.tsIP;
          nixos-pveVM = systemsConfig.nixos-pveVM.tsIP;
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

    virtualisation.quadlet.containers.${stack}.stack-files = [
      "${cfg.settingsEdgeIngressFile}:${configDir}/conf.d/10-edge-ingress.yml"
    ];
  };
}
