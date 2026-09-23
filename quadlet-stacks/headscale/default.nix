# Stack docs: <https://headscale.net/>
#
# ### User Management
# ```bash
# # Create a user (namespace)
# podman exec -it headscale headscale users create <username>
#
# # List users
# podman exec -it headscale headscale users list
# ```
#
# ### Pre-authenticated Keys
# ```bash
# # Generate a reusable authentication key (valid for 24 hours)
# podman exec -it headscale headscale preauthkeys create --user <userid> --reusable --expiration 24h
# ```
#
# ### Client Connection
# ```bash
# # Connect a client node to Headscale
# sudo tailscale up --login-server https://hs.<domain> --authkey <preauthkey>
# ```
#
# ### Node Management
# ```bash
# # List registered nodes and their assigned Tailscale IPs
# podman exec -it headscale headscale nodes list
# ```
{
  config,
  lib,
  pkgs,
  systemInfo,
  stackCommon,
  ...
}:
with lib; let
  stack = "headscale";
  stackMetadata = {
    displayName = "Headscale";
    group = "Networking";
    description = "An open source, self-hosted implementation of the Tailscale coordination server";
  };

  cfg = config.hmStacks.${stack};
  appCfg = config.virtualisation.quadlet.containers.${stack};
  dataDir = "${stackCommon.stacksDataDir}/${stack}";
  configDir = "${stackCommon.stacksConfigDir}/${stack}";

  yaml = pkgs.formats.yaml {};
in {
  imports = [
    ./oidc.nix
  ];

  options.hmStacks.${stack} = {
    enable = mkEnableOption stackMetadata.displayName;

    imageVersion = mkOption {
      type = types.str;
      default = "latest";
      description = "The specific container image tag/version to deploy.";
    };

    port = mkOption {
      type = types.str;
      default = "8080";
      description = "The internal container HTTP port exposed to the reverse proxy.";
    };

    stunPort = mkOption {
      type = types.port;
      default = 3478;
      description = "The UDP STUN port for NAT traversal.";
    };

    baseDomain = mkOption {
      type = types.str;
      default = "ts.${systemInfo.domain}";
      description = "Base domain used for MagicDNS.";
    };

    settingsFile = mkOption {
      inherit (yaml) type;
      apply = yaml.generate "config.yaml";
      description = ''
        Structured configuration settings for ${stackMetadata.displayName}.
        These values are serialized to YAML and provided to the container.

        <https://headscale.net/configuration/>
      '';
    };
  };

  config = mkIf cfg.enable {
    hmStacks.${stack}.settingsFile = mkDefault (import ./settings-config.nix {
      inherit cfg appCfg stackCommon lib;
    });

    virtualisation.quadlet.containers.${stack} = {
      inherit stackMetadata;

      stack-files = [
        "${cfg.settingsFile}:${configDir}/config.yaml"
      ];

      containerConfig = {
        image = "ghcr.io/juanfont/headscale:${cfg.imageVersion}";

        exec = "serve";

        publishPorts = [
          "${toString cfg.stunPort}:${toString cfg.stunPort}/udp"
        ];

        volumes = [
          "${dataDir}:/var/lib/headscale:rw"
          "${configDir}:/etc/headscale:rw"
        ];

        environments = {
          HEADSCALE_CONFIG = "/etc/headscale/config.yaml";
        };
      };

      traefik-ext = {
        enable = true;
        inherit (cfg) port;
        subdomain = "hs";
        expose = true;
      };

      homepage-ext = {
        enable = true;
        icon = "headscale.png";
      };

      gatus-ext = {
        enable = true;
        endpoint = "/health";
        conditions = ["[STATUS] == 200"];
      };
    };
  };
}
