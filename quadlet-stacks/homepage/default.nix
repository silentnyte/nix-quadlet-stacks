# Stack docs: <https://gethomepage.dev/>
{
  config,
  lib,
  pkgs,
  stackCommon,
  systemInfo,
  hmUser,
  ...
}:
with lib; let
  stack = "homepage";
  stackMeta = {
    displayName = "Homepage";
    group = "Observability";
    description = "Hosts a customizable application dashboard";
  };

  cfg = config.hmStacks.${stack};
  appCfg = config.virtualisation.quadlet.containers.${stack};
  configDir = "${stackCommon.stacksConfigDir}/${stack}";

  yaml = pkgs.formats.yaml {};
in {
  imports = [
    (import ../docker-socket-proxy/mkSocketProxyOptionModule.nix {
      inherit stack;
      targetLocation = "/var/run/docker.sock";
    })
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
      apply = yaml.generate "settings.yaml";
      description = ''
        Structured configuration settings for ${stackMeta.displayName}.
        These values are serialized to YAML and provided to the container.

        <https://gethomepage.dev/configs/settings/>
      '';
    };

    settingsBookmarksFile = mkOption {
      inherit (yaml) type;
      apply = yaml.generate "bookmarks.yaml";
      description = ''
        Homepage bookmarks configuration.
        <https://gethomepage.dev/configs/bookmarks>
      '';
    };

    settingsServicesFile = mkOption {
      inherit (yaml) type;
      apply = yaml.generate "services.yaml";
      description = ''
        Homepage services configuration.
        <https://gethomepage.dev/configs/services>
      '';
    };

    settingsWidgetsFile = mkOption {
      inherit (yaml) type;
      apply = yaml.generate "widgets.yaml";
      description = ''
        Homepage widgets configuration.
        <https://gethomepage.dev/configs/info-widgets/>
      '';
    };

    settingsDockerFile = mkOption {
      inherit (yaml) type;
      apply = yaml.generate "docker.yaml";
      description = ''
        Homepage docker configuration.
        <https://gethomepage.dev/configs/docker>
      '';
    };
  };

  config = mkIf cfg.enable {
    hmStacks.${stack} = {
      settingsBookmarksFile = mkDefault [];
      settingsServicesFile = mkDefault [];
      settingsWidgetsFile = mkDefault [
        {
          resources = {
            cpu = true;
            memory = true;
            label = "System";
          };
        }
        {
          resources = {
            disk = "/";
            label = "Storage";
          };
        }
        {
          search = {
            provider = "google";
            focus = false;
            target = "_blank";
          };
        }
      ];

      settingsDockerFile = mkDefault (
        if cfg.useSocketProxy
        then {
          local = {
            host = "docker-socket-proxy";
            port = config.virtualisation.quadlet.containers.docker-socket-proxy.meta.port;
          };
        }
        else {
          local = {
            socket = "/var/run/docker.sock";
          };
        }
      );

      # <https://gethomepage.dev/configs/settings/>
      settingsFile = mkDefault {
        title = "${systemInfo.subdomain} Homepage";
        statusStyle = "dot";
        useEqualHeights = true;
      };
    };

    virtualisation.quadlet.containers.${stack} = {
      meta =
        stackMeta
        // {
          port = mkDefault "3000";
          subdomain = mkDefault "home.${systemInfo.subdomain}";
          healthPath = mkDefault "/";
          healthConditions = mkDefault ["[STATUS] == 200"];
        };

      stack-files = [
        "${cfg.settingsBookmarksFile}:${configDir}/bookmarks.yaml"
        "${cfg.settingsServicesFile}:${configDir}/services.yaml"
        "${cfg.settingsWidgetsFile}:${configDir}/widgets.yaml"
        "${cfg.settingsDockerFile}:${configDir}/docker.yaml"
        "${cfg.settingsFile}:${configDir}/settings.yaml"
      ];

      containerConfig = {
        image = "ghcr.io/gethomepage/homepage:${cfg.imageVersion}";

        healthStartPeriod = "90s";
        healthInterval = "15s";
        healthTimeout = "10s";
        healthRetries = 3;

        # userns = "keep-id";
        # user = "1000:100";

        volumes = [
          # FIXME(homepage): Warning: Could not chown /app/config; continuing anyway
          "${pkgs.tzdata}/share/zoneinfo:/usr/share/zoneinfo:ro"
          "${configDir}:/app/config:rw"
          # Socket mount is managed by mkSocketProxyOptionModule
        ];

        environments = mkMerge [
          {
            PUID = toString hmUser.uid;
            PGID = toString hmUser.gid;
          }
          (mkIf config.hmStacks.traefik.enable {
            HOMEPAGE_ALLOWED_HOSTS = appCfg.meta.externalHost;
          })
        ];
      };

      homepage-ext.enable = false;
    };
  };
}
