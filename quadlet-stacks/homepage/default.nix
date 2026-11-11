# Stack docs: <https://gethomepage.dev/>
{
  config,
  lib,
  pkgs,
  stackCommon,
  systemInfo,
  mkSettingsOption,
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
      default = "v2.7.0";
      description = "The specific container image tag/version to deploy.";
    };

    settings = mkSettingsOption {
      format = yaml;
      description = ''
        Structured configuration settings for ${stackMeta.displayName}.
        Serialized to YAML and mounted via `stack-files`. Override with a custom path to supply an external file.

        <https://gethomepage.dev/configs/settings/>
      '';
    };

    bookmarks = mkSettingsOption {
      format = yaml;
      default = [];
      description = ''
        Homepage bookmarks configuration structure.
        <https://gethomepage.dev/configs/bookmarks>
      '';
    };

    services = mkSettingsOption {
      format = yaml;
      default = [];
      description = ''
        Homepage services configuration structure.
        <https://gethomepage.dev/configs/services>
      '';
    };

    widgets = mkSettingsOption {
      format = yaml;
      default = [];
      description = ''
        Homepage widgets configuration structure.
        <https://gethomepage.dev/configs/info-widgets/>
      '';
    };

    docker = mkSettingsOption {
      format = yaml;
      description = ''
        Homepage docker configuration structure.
        <https://gethomepage.dev/configs/docker>
      '';
    };
  };

  config = mkIf cfg.enable {
    hmStacks.${stack} = {
      bookmarks = mkDefault [];
      services = mkDefault [];
      widgets = mkDefault [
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

      docker = mkDefault (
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
      settings = mkDefault {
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
        "${cfg.bookmarks}:${configDir}/bookmarks.yaml"
        "${cfg.services}:${configDir}/services.yaml"
        "${cfg.widgets}:${configDir}/widgets.yaml"
        "${cfg.docker}:${configDir}/docker.yaml"
        "${cfg.settings}:${configDir}/settings.yaml"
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
