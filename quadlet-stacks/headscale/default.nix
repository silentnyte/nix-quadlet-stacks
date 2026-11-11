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
  systemsConfig ? {},
  mkSettingsOption,
  ...
}:
with lib; let
  stack = "headscale";
  stackMeta = {
    displayName = "Headscale";
    group = "Networking";
    description = "An open source, self-hosted implementation of the Tailscale coordination server";
  };

  cfg = config.hmStacks.${stack};
  appCfg = config.virtualisation.quadlet.containers.${stack};
  dataDir = "${stackCommon.stacksDataDir}/${stack}";
  configDir = "${stackCommon.stacksConfigDir}/${stack}";

  yaml = pkgs.formats.yaml {};
  json = pkgs.formats.json {};
in {
  imports = [
    ./oidc.nix
    ./service-oidc-watchdog.nix
  ];

  options.hmStacks.${stack} = {
    enable = mkEnableOption stackMeta.displayName;

    # renovate: datasource=docker depName=ghcr.io/juanfont/headscale
    imageVersion = mkOption {
      type = types.str;
      default = "v0.29.7";
      description = "The specific container image tag/version to deploy.";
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

    acl.enable = mkEnableOption "Headscale ACL packet filtering policy";

    settings = mkSettingsOption {
      format = yaml;
      fileName = "config.yaml";
      description = ''
        Structured configuration settings for ${stackMeta.displayName}.
        Serialized to YAML and mounted via `stack-files`. Override with a custom path to supply an external file.

        <https://headscale.net/configuration/>
      '';
    };
  };

  config = mkIf cfg.enable {
    hmStacks.${stack}.settings = mkDefault (import ./settings-config.nix {
      inherit cfg appCfg stackCommon lib;
    });

    virtualisation.quadlet.containers.${stack} = {
      backup-ext = {
        type = "sqlite";
        paths = ["${dataDir}/db.sqlite"];
      };

      meta =
        stackMeta
        // {
          port = mkDefault "8080";
          subdomain = mkDefault "hs";
          expose = mkDefault true;
          metricsPort = mkDefault "9090";
          healthPath = mkDefault "/health";
        };

      stack-files =
        [
          "${cfg.settings}:${configDir}/config.yaml"
        ]
        ++ optional cfg.acl.enable "${json.generate "acl.json" (import ./settings-acl.nix {inherit systemsConfig;})}:${configDir}/acl.json";

      containerConfig = {
        image = "ghcr.io/juanfont/headscale:${cfg.imageVersion}";

        healthCmd = null;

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
    };
  };
}
