# Stack docs: <https://gethomepage.dev/>
{
  config,
  lib,
  pkgs,
  stackCommon,
  systemInfo,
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
  options.hmStacks.${stack} = {
    enable = mkEnableOption stackMeta.displayName;

    # renovate: datasource=docker depName=ghcr.io/gethomepage/homepage
    imageVersion = mkOption {
      type = types.str;
      default = "v2.4.0";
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
        if appCfg.socket-proxy-ext.useProxy
        then {
          local = {
            host = "socket-proxy";
            port = config.virtualisation.quadlet.containers.socket-proxy.meta.port;
          };
        }
        else {
          local = {
            socket = appCfg.socket-proxy-ext.targetLocation;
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
          socketProxy = mkDefault true;
          subdomain = mkDefault "home.${systemInfo.subdomain}";
          healthPath = mkDefault "/api/healthcheck";
        };

      socket-proxy-ext.permissions = {
        GET = [
          config.hmStacks.socket-proxy.sections.containers
          config.hmStacks.socket-proxy.sections.info
          config.hmStacks.socket-proxy.sections.events
        ];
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

        # Dockerfile HEALTHCHECK "wget --no-verbose --tries=1 --spider -Y off http://127.0.0.1:$PORT/api/healthcheck || exit 1"
        healthCmd = "wget -q -O /dev/null -T 3 -t 1 -Y off -nv http://127.0.0.1:${appCfg.meta.port}${appCfg.meta.healthPath}";
        healthStartupRetries = 20;

        volumes = [
          # FIXME(homepage): Warning: Could not chown /app/config; continuing anyway
          "${pkgs.tzdata}/share/zoneinfo:/usr/share/zoneinfo:ro"
          "${configDir}:/app/config:rw"
          # Socket mount is managed by socket-proxy-ext
        ];

        environments = {
          PUID = "0";
          PGID = "0";
          HOMEPAGE_ALLOWED_HOSTS = lib.concatStringsSep "," [
            appCfg.meta.externalHost
            "${appCfg.meta.internalHost}:${appCfg.meta.port}"
          ];
        };
      };

      homepage-ext.enable = false;
    };
  };
}
