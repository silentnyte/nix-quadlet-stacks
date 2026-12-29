# Stack docs: <https://github.com/matter-js/matterjs-server>
{
  config,
  lib,
  stackCommon,
  ...
}:
with lib; let
  stack = "matter-server";
  stackMeta = {
    displayName = "Matter Server";
    group = "Automation";
    description = "Matter Controller and server implementation in JavaScript";
  };

  cfg = config.hmStacks.${stack};
  appCfg = config.virtualisation.quadlet.containers.${stack};
  dataDir = "${stackCommon.stacksDataDir}/${stack}";
in {
  options.hmStacks.${stack} = {
    enable = mkEnableOption stackMeta.displayName;

    # renovate: datasource=docker depName=ghcr.io/matter-js/matterjs-server
    imageVersion = mkOption {
      type = types.str;
      default = "1.6.2";
      description = "The specific container image tag/version to deploy.";
    };

    primaryInterface = mkOption {
      type = types.nullOr types.str;
      default = null;
      example = "eth0";
      description = "Primary network interface for mDNS discovery (PRIMARY_INTERFACE). Prevents mDNS packet routing issues across multiple host network interfaces.";
    };

    extraEnv = mkOption {
      type = types.attrsOf types.str;
      default = {};
      description = "Extra environment variables passed to the container.";
    };

    # --- Observability ---
    grafanaDashboards = mkOption {
      type = types.listOf types.path;
      default = optional (builtins.pathExists ./grafana_dashboard.json) ./grafana_dashboard.json;
      description = "List of Grafana dashboard JSON files to provision for this stack.";
    };

    openobserveDashboards = mkOption {
      type = types.listOf types.path;
      default = optional (builtins.pathExists ./o2_dashboard.json) ./o2_dashboard.json;
      description = "List of OpenObserve dashboard JSON files to provision for this stack.";
    };
  };

  config = mkIf cfg.enable {
    hmStacks.traefik.extraDynamicConfig = {
      http = {
        routers.${stack} = {
          rule = "Host(`${appCfg.meta.subdomain}.${config.hmStacks.traefik.domain}`)";
          service = stack;
          entryPoints = [
            "websecure"
            "websecure-internal"
          ];
          tls = {};
          middlewares =
            ["private-chain@file"]
            ++ optional ((config.hmStacks.authelia.enable or false) || (stackCommon.authUrl != null)) "authelia@file";
        };
        services.${stack} = {
          loadBalancer = {
            servers = [
              {url = "http://host.containers.internal:${appCfg.meta.port}";}
            ];
          };
        };
      };
    };

    virtualisation.quadlet.containers.${stack} = {
      traefik-ext.enable = false;

      meta =
        stackMeta
        // {
          port = mkDefault "5580";
          subdomain = mkDefault "matter";
          icon = mkDefault "matter";
          healthPath = mkDefault "/";
          internalHost = "host.containers.internal";
          hostNetwork = true;
        };

      containerConfig = {
        image = "ghcr.io/matter-js/matterjs-server:${cfg.imageVersion}";

        # Host networking is injected by `stack-defaults.nix` via `meta.hostNetwork = true`.
        userns = "keep-id";
        user = "1000:100";

        # healthCmd = "/usr/local/bin/healthcheck.sh";

        volumes = [
          "${dataDir}:/data:rw"
        ];

        environments =
          {
            STORAGE_PATH = "/data";
            PORT = appCfg.meta.port;
            LOG_LEVEL = "warn";
            MATTER_LOG_FORMAT = "ansi";
            PRODUCTION_MODE = "true";
          }
          // optionalAttrs (cfg.primaryInterface != null) {
            PRIMARY_INTERFACE = cfg.primaryInterface;
          }
          // cfg.extraEnv;
      };
    };
  };
}
