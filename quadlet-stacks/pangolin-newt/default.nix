# Stack docs: <https://docs.pangolin.net/manage/sites/understanding-sites#newt-site-recommended>
{
  config,
  lib,
  stackCommon,
  ...
}:
with lib; let
  stack = "pangolin-newt";
  stackMeta = {
    displayName = "Pangolin Newt";
    group = "Networking";
    description = "Provides lightweight, client-side agent for the Pangolin";
  };

  cfg = config.hmStacks.${stack};
  appCfg = config.virtualisation.quadlet.containers.${stack};
in {
  options.hmStacks.${stack} = {
    enable = mkEnableOption stackMeta.displayName;

    # renovate: datasource=docker depName=ghcr.io/fosrl/newt
    imageVersion = mkOption {
      type = types.str;
      default = "1.19.1";
      description = "The specific container image tag/version to deploy.";
    };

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

    pangolinEndpoint = mkOption {
      type = types.path;
      example = config.sops.secrets."${stack}/pangolin_endpoint".path;
      description = "Path to a sensitive file (e.g., API key or cert) to be mounted into the container.";
    };

    newtId = mkOption {
      type = types.path;
      example = config.sops.secrets."${stack}/newt_id".path;
      description = "Path to a sensitive file (e.g., API key or cert) to be mounted into the container.";
    };

    newtSecret = mkOption {
      type = types.path;
      example = config.sops.secrets."${stack}/newt_secret".path;
      description = "Path to a sensitive file (e.g., API key or cert) to be mounted into the container.";
    };
  };

  config = mkIf cfg.enable {
    virtualisation.quadlet.containers.${stack} = {
      meta =
        stackMeta
        // {
          ip = mkDefault "${config.hmStacks.traefik.network.subnet}.21";
          port = mkDefault "2112";
          socketProxy = mkDefault true;
          metricsPort = mkDefault "2112";
          icon = mkDefault "pangolin";
          # healthPath = mkDefault "/";
          # healthConditions = mkDefault ["[CONNECTED] == true"];
        };

      socket-proxy-ext.permissions = {
        GET = with config.hmStacks.socket-proxy.sections; [
          containers
        ];
      };

      stack-secrets = {
        "pangolin_endpoint" = {
          source = cfg.pangolinEndpoint;
          type = "env";
          target = "PANGOLIN_ENDPOINT";
        };
        "newt_id" = {
          source = cfg.newtId;
          type = "env";
          target = "NEWT_ID";
        };
        "newt_secret" = {
          source = cfg.newtSecret;
          type = "env";
          target = "NEWT_SECRET";
        };
      };

      containerConfig = {
        image = "ghcr.io/fosrl/newt:${cfg.imageVersion}";

        healthCmd = "wget -q -O /dev/null -T 3 -t 1 -Y off -nv http://127.0.0.1:${appCfg.meta.metricsPort}/metrics";
        healthInterval = "60s";

        # addCapabilities = [
        #   "NET_ADMIN"
        # ];

        # <https://docs.pangolin.net/manage/sites/configure-site>
        environments = {
          DOCKER_SOCKET = appCfg.socket-proxy-ext.socketHost;
          NEWT_METRICS_PROMETHEUS_ENABLED = boolToString appCfg.alloy-ext.metricsEnabled;
          NEWT_ADMIN_ADDR = ":${appCfg.meta.port}";
          LOG_LEVEL = "INFO";
        };
      };

      traefik-ext.enable = false;

      homepage-ext = {
        hideVisitURL = stackCommon.grafanaUrl == null;
        href =
          if stackCommon.grafanaUrl != null
          then "${stackCommon.grafanaUrl}/d/${stack}"
          else "";
      };
    };
  };
}
