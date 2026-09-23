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
  stackMetadata = {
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
    enable = mkEnableOption stackMetadata.displayName;

    imageVersion = mkOption {
      type = types.str;
      default = "latest";
      description = "The specific container image tag/version to deploy.";
    };

    port = mkOption {
      type = types.str;
      default = "3000";
      description = "The internal container port exposed to the reverse proxy or network.";
    };

    settingsFile = mkOption {
      inherit (yaml) type;
      apply = yaml.generate "settings.yaml";
      description = ''
        Structured configuration settings for ${stackMetadata.displayName}.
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
            port = config.hmStacks.docker-socket-proxy.port;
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
      inherit stackMetadata;

      stack-files = [
        "${cfg.settingsBookmarksFile}:${configDir}/bookmarks.yaml"
        "${cfg.settingsServicesFile}:${configDir}/services.yaml"
        "${cfg.settingsWidgetsFile}:${configDir}/widgets.yaml"
        "${cfg.settingsDockerFile}:${configDir}/docker.yaml"
        "${cfg.settingsFile}:${configDir}/settings.yaml"
      ];

      containerConfig = {
        image = "ghcr.io/gethomepage/homepage:${cfg.imageVersion}";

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
            HOMEPAGE_ALLOWED_HOSTS = appCfg.traefik-ext.host;
          })
        ];
      };

      traefik-ext = {
        enable = true;
        subdomain = "home.${systemInfo.subdomain}";
        inherit (cfg) port;
      };

      gatus-ext = {
        enable = true;
        group = "Observability";
      };
    };
  };
}
