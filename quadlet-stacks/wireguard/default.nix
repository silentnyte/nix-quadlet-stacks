# Stack docs: <https://docs.procustodibus.com/guide/wireguard/container/#docker-compose>
{
  config,
  lib,
  pkgs,
  ...
}:
with lib; let
  stack = "wireguard";
  stackMeta = {
    displayName = "WireGuard";
    group = "Networking";
    description = "Fast, modern, secure VPN tunnel";
  };
  ipAddress = "${config.hmStacks.traefik.network.subnet}.20";

  cfg = config.hmStacks.${stack};
  utils = pkgs.callPackage ../../lib {inherit config;};

  # The template for wg0.conf
  wgTemplate = pkgs.writeText "wg0.conf.tmpl" ''
    [Interface]
    PrivateKey = {{ file.Read "${cfg.privateKeyFile}" | strings.TrimSpace }}
    Address = ${cfg.wgAddress}
    ${optionalString (cfg.port != null) "ListenPort = ${toString cfg.port}"}
    MTU = 1420

    ${concatMapStringsSep "\n\n" (peer: ''
        [Peer]
        PublicKey = {{ file.Read "${peer.publicKey}" | strings.TrimSpace }}
        ${optionalString (peer.endpoint != null) "Endpoint = {{ file.Read \"${peer.endpoint}\" | strings.TrimSpace }}"}
        AllowedIPs = ${peer.allowedIPs}
        ${optionalString (peer.persistentKeepalive != null) "PersistentKeepalive = ${toString peer.persistentKeepalive}"}
      '')
      cfg.peers}
  '';
in {
  options.hmStacks.${stack} = {
    enable = mkEnableOption stackMeta.displayName;

    # renovate: datasource=docker depName=docker.io/procustodibus/wireguard
    imageVersion = mkOption {
      type = types.str;
      default = "v1.0.20260223";
      description = "The specific container image tag/version to deploy.";
    };

    port = mkOption {
      type = types.nullOr types.port;
      default = 51820;
      description = "The UDP port to expose for the WireGuard interface. Set to null if running strictly as a client.";
    };

    privateKeyFile = mkOption {
      type = types.path;
      description = "Path to the sops-managed secret file containing the WireGuard private key.";
    };

    wgAddress = mkOption {
      type = types.str;
      description = "The WireGuard interface IP address (e.g. 192.0.2.1/32).";
    };

    peers = mkOption {
      type = types.listOf (types.submodule {
        options = {
          publicKey = mkOption {type = types.str;};
          endpoint = mkOption {
            type = types.nullOr types.str;
            default = null;
          };
          allowedIPs = mkOption {type = types.str;};
          persistentKeepalive = mkOption {
            type = types.nullOr types.int;
            default = null;
          };
        };
      });
      default = [];
      description = "List of WireGuard peers.";
    };

    routes = mkOption {
      type = types.listOf types.str;
      default = [];
      description = "List of remote destination subnets to route through this WireGuard container (e.g. ['10.0.100.0/24']). These will be added as static routes to the Podman bridge network.";
    };
  };

  config = mkIf cfg.enable {
    virtualisation.quadlet.containers.${stack} = {
      meta =
        stackMeta
        // {
          ip = mkDefault ipAddress;
        };

      serviceConfig.ExecStartPre = [
        (lib.getExe (utils.mkGomplateScript {
          name = "wireguard-config";
          templateFile = wgTemplate;
          runtimeConfigPath = "\"\${XDG_RUNTIME_DIR}/wireguard/wg0.conf\"";
        }))
      ];

      containerConfig = {
        image = "docker.io/procustodibus/wireguard:${cfg.imageVersion}";

        healthCmd = "wg show";
        healthInterval = "60s";

        addCapabilities = ["NET_ADMIN"];

        sysctl = {
          "net.ipv4.ip_forward" = "1";
        };

        publishPorts = optional (cfg.port != null) "${toString cfg.port}:${toString cfg.port}/udp";

        volumes = [
          "%t/wireguard:/etc/wireguard:ro"
        ];
      };
    };

    virtualisation.quadlet.networks.${config.hmStacks.traefik.network.name} = mkIf (cfg.enable && cfg.routes != [] && config.hmStacks.traefik.enable) {
      networkConfig.podmanArgs = map (route: "--route=${route},${ipAddress}") cfg.routes;
    };
  };
}
