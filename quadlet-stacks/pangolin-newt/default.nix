# Stack docs: <https://docs.pangolin.net/manage/sites/understanding-sites#newt-site-recommended>
{
  config,
  lib,
  stackCommon,
  ...
}:
with lib; let
  stack = "pangolin-newt";
  stackMetadata = {
    displayName = "Pangolin Newt";
    group = "Networking";
    description = "Provides lightweight, client-side agent for the Pangolin";
  };

  cfg = config.hmStacks.${stack};
  appCfg = config.virtualisation.quadlet.containers.${stack};

  internalUrl = "http://${stack}:${cfg.port}";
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
      default = "2112";
      description = "The internal container port exposed to the reverse proxy or network.";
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
      inherit stackMetadata;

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

      containerConfig =
        {
          image = "ghcr.io/fosrl/newt:${cfg.imageVersion}";

          # addCapabilities = [
          #   "NET_ADMIN"
          # ];

          # <https://docs.pangolin.net/manage/sites/configure-site>
          environments = {
            DOCKER_SOCKET = config.hmStacks.docker-socket-proxy.address;
            NEWT_METRICS_PROMETHEUS_ENABLED = boolToString appCfg.alloy-ext.metricsEnabled;
            NEWT_ADMIN_ADDR = ":${cfg.port}";
            LOG_LEVEL = "INFO";
          };
        }
        // lib.optionalAttrs config.hmStacks.traefik.enable {
          networks = ["${config.hmStacks.traefik.network.name}:ip=${config.hmStacks.traefik.network.subnet}.21"] ++ (optional cfg.useSocketProxy "docker-socket-proxy");
        };

      alloy-ext = {
        metricsPort = cfg.port;
      };

      homepage-ext = {
        enable = true;
        icon = "pangolin.png";
        hideVisitURL = stackCommon.grafanaUrl == null;
        href =
          if stackCommon.grafanaUrl != null
          then "${stackCommon.grafanaUrl}/d/${stack}"
          else "";
      };

      gatus-ext = {
        enable = true;
        baseUrl = internalUrl;
        conditions = [
          "[CONNECTED] == true"
        ];
      };
    };
  };
}
