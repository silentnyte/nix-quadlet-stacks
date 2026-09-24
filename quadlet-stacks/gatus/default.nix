# Stack docs: <https://gatus.io/docs>
{
  config,
  lib,
  pkgs,
  stackCommon,
  systemInfo,
  ...
}:
with lib; let
  stack = "gatus";
  stackMeta = {
    displayName = "Gatus";
    group = "Observability";
    description = "Monitors service health and uptime dynamically";
  };

  cfg = config.hmStacks.${stack};
  appCfg = config.virtualisation.quadlet.containers.${stack};
  dataDir = "${config.hmStacks.common.stacksDataDir}/${stack}";
  configDir = "${stackCommon.stacksConfigDir}/${stack}";

  yaml = pkgs.formats.yaml {};

  utils = pkgs.callPackage ../../lib/utils.nix {inherit config;};
in {
  imports = [
    (import ../docker-socket-proxy/mkSocketProxyOptionModule.nix {
      inherit stack;
      targetLocation = "/var/run/docker.sock";
    })
    ./gatus-ext.nix
  ];
  options.hmStacks.${stack} = {
    enable = mkEnableOption stackMeta.displayName;

    imageVersion = mkOption {
      type = types.str;
      default = "latest";
      description = "The specific container image tag/version to deploy.";
    };

    settingsFile = mkOption {
      inherit (yaml) type;
      apply = yaml.generate "config.yaml";
      description = ''
        Structured configuration settings for ${stackMetadata.displayName}.
        These values are serialized to YAML and provided to the container.

        <https://gatus.io/docs>
      '';
    };
  };

  config = mkIf cfg.enable (let
    extEndpoints = utils.mkGatusEndpoints config.virtualisation.quadlet.containers;
  in {
    hmStacks.${stack}.settingsFile = mkDefault (let
      baseSettings = import ./settings-config.nix;
    in
      baseSettings
      // {
        endpoints = (baseSettings.endpoints or []) ++ extEndpoints;
      });

    virtualisation.quadlet.containers.${stack} = {
      meta =
        stackMeta
        // {
          port = mkDefault "8080";
          subdomain = mkDefault "${stack}.${systemInfo.subdomain}";
        };

      stack-files = [
        "${cfg.settingsFile}:${configDir}/config.yaml"
      ];

      stack-secrets = mkIf (stackCommon.ntfyUrl != null && config.hmStacks.ntfy.ntfyAdminToken or null != null) {
        "ntfy_admin_token" = {
          source = config.hmStacks.ntfy.ntfyAdminToken;
          type = "env";
          target = "NTFY_ADMIN_TOKEN";
        };
      };

      containerConfig = {
        image = "docker.io/twinproduction/gatus:${cfg.imageVersion}";
        # userns = "keep-id";
        # user = "1000:100";

        volumes = [
          "${pkgs.tzdata}/share/zoneinfo:/usr/share/zoneinfo:ro"
          "${dataDir}:/data:rw"
          "${configDir}:/config:rw"
          # Socket mount is managed by mkSocketProxyOptionModule
        ];

        environments = {
          GATUS_LOG_LEVEL = "WARN";
          NTFY_URL = stackCommon.ntfyUrl;
        };
      };

      homepage-ext.widget = mkDefault {
        type = "gatus";
        url = appCfg.meta.internalUrl;
      };
    };
  });
}
