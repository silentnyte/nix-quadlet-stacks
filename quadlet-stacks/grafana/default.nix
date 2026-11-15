# Stack docs: <https://grafana.com/docs/grafana/latest/>
{
  config,
  lib,
  pkgs,
  systemInfo,
  stackCommon,
  mkSettingsOption,
  ...
}:
with lib; let
  stack = "grafana";
  stackMeta = {
    displayName = "Grafana";
    group = "Observability";
    description = "Visualizes metrics, logs, and traces interactively";
  };

  cfg = config.hmStacks.${stack};
  appCfg = config.virtualisation.quadlet.containers.${stack};
  dataDir = "${stackCommon.stacksDataDir}/${stack}";
  configDir = "${stackCommon.stacksConfigDir}/${stack}";

  ini = pkgs.formats.ini {};
  yaml = pkgs.formats.yaml {};
in {
  imports = [./oidc.nix];

  options.hmStacks.${stack} = {
    enable = mkEnableOption stackMeta.displayName;

    # renovate: datasource=docker depName=docker.io/grafana/grafana
    imageVersion = mkOption {
      type = types.str;
      default = "13.3.0";
      description = "The specific container image tag/version to deploy.";
    };

    adminUser = mkOption {
      type = types.attrs;
      default = systemInfo.adminUser;
      description = "The administrative user record for initial setup or authentication.";
    };

    adminPassword = mkOption {
      type = types.path;
      example = config.sops.secrets."${stack}/admin_password".path;
      description = "Path to a sensitive file (e.g., API key or cert) to be mounted into the container.";
    };

    settings = mkSettingsOption {
      format = ini;
      description = ''
        Structured configuration settings for ${stackMeta.displayName}.
        Serialized to INI and mounted via `stack-files`. Override with a custom path to supply an external file.

        <https://grafana.com/docs/grafana/latest/setup-grafana/configure-grafana/>
      '';
    };

    datasources = mkSettingsOption {
      format = yaml;
      description = ''
        Grafana datasources configuration structure.
        Serialized to YAML and mounted via `stack-files`. Override with a custom path to supply an external file.
      '';
    };

    dashboardProvider = mkSettingsOption {
      format = yaml;
      description = ''
        Grafana dashboard provider configuration structure.
        Serialized to YAML and mounted via `stack-files`. Override with a custom path to supply an external file.
      '';
    };

    alerting = mkSettingsOption {
      format = yaml;
      default = {apiVersion = 1;};
      description = ''
        Grafana alerting rules configuration structure.
        Serialized to YAML and mounted via `stack-files`. Override with a custom path to supply an external file.
      '';
    };

    enableAlerting = mkOption {
      type = types.bool;
      default = false;
      description = "Whether to enable Grafana alerting rules (warning: prone to alert fatigue).";
    };

    pluginsProvisioning = mkSettingsOption {
      format = yaml;
      default = {
        apiVersion = 1;
        apps = [];
      };
      description = ''
        Grafana plugins provisioning configuration (plugins.yaml).
        <https://grafana.com/docs/grafana/latest/administration/provisioning/#plugins>
      '';
    };

    plugins = mkOption {
      type = types.listOf types.str;
      default = [];
      example = ["grafana-clock-panel"];
      description = "List of Grafana plugins to install via GF_INSTALL_PLUGINS environment variable.";
    };

    dashboards = mkOption {
      type = types.attrsOf (types.listOf types.path);
      default =
        filterAttrs
        (_stackName: dashboards: dashboards != [])
        (
          mapAttrs
          (
            _stackName: stackCfg:
              if (stackCfg ? enable && stackCfg.enable && stackCfg ? grafanaDashboards)
              then stackCfg.grafanaDashboards
              else []
          )
          config.hmStacks
        );
      description = "Attribute set of stack names to their dashboard JSON files";
    };

    grafanaDashboards = mkOption {
      type = types.listOf types.path;
      default = [];
      description = "List of Grafana dashboard JSON files to provision for this stack.";
    };
  };

  config = mkIf cfg.enable {
    hmStacks.common.grafanaUrl = mkDefault appCfg.meta.externalUrl;

    hmStacks.${stack} = {
      settings = mkDefault (
        recursiveUpdate
        (import ./settings-grafana.nix {inherit lib cfg;})
        (optionalAttrs config.hmStacks.traefik.enable {
          server.root_url = appCfg.meta.externalUrl;
        })
      );
      datasources = mkDefault (import ./settings-datasources.nix {inherit lib stackCommon;});
      dashboardProvider = mkDefault (import ./settings-dashboard-provider.nix {dashboardPath = "/var/lib/grafana/dashboards";});
      alerting = mkIf (cfg.enableAlerting && stackCommon.alertmanagerUrl != null) (mkDefault (import ./settings-alerting.nix {inherit appCfg stackCommon;}));
    };

    virtualisation.quadlet.containers.${stack} = {
      # Dashboards, datasources, and alerting are 100% declarative in Nix
      # backup-ext = {
      #   type = "sqlite";
      #   paths = ["${dataDir}/grafana.db"];
      # };

      meta =
        stackMeta
        // {
          port = mkDefault "3000";
          healthPath = mkDefault "/api/health";
          healthConditions = [
            "[STATUS] == 200"
            "[BODY].database == ok"
          ];
        };

      stack-secrets = {
        "admin_password" = {source = cfg.adminPassword;};
      };

      stack-files =
        [
          "${cfg.settings}:${configDir}/grafana.ini"
          "${cfg.datasources}:${configDir}/provisioning/datasources/datasources.yaml"
        ]
        ++ optional cfg.enableAlerting "${cfg.alerting}:${configDir}/provisioning/alerting/alerting.yaml"
        ++ optional (cfg.dashboards != {}) "${cfg.dashboardProvider}:${configDir}/provisioning/dashboards/dashboard_provider.yaml"
        ++ optional (cfg.pluginsProvisioning.apps != []) "${cfg.pluginsProvisioning}:${configDir}/provisioning/plugins/plugins.yaml"
        ++ (flatten (mapAttrsToList (
            stackName: dashboardList:
              map (dashboard: "${dashboard}:${dataDir}/dashboards/${stackName}-${baseNameOf dashboard}") dashboardList
          )
          cfg.dashboards));

      containerConfig = {
        image = "docker.io/grafana/grafana:${cfg.imageVersion}";

        userns = "keep-id";
        user = "1000:100";

        healthCmd = "curl -fsS -o /dev/null --connect-timeout 2 --max-time 3 --noproxy '*' http://127.0.0.1:${appCfg.meta.port}${appCfg.meta.healthPath}";

        volumes = [
          "${dataDir}:/var/lib/grafana:rw"
          "${configDir}:/etc/grafana:rw"
        ];

        environments = {
          GF_LOG_LEVEL = "warn";
          GF_AUTH_DISABLE_LOGIN_FORM = mkIf (!cfg.oidc.enable) "true";
          GF_PLUGINS_PREINSTALL = mkIf (cfg.plugins != []) (concatStringsSep "," cfg.plugins);
          GF_PLUGINS_PREINSTALL_SYNC = mkIf (cfg.plugins != []) "true";
          GF_PLUGINS_PREINSTALL_AUTO_UPDATE = "false";
          GF_ANALYTICS_REPORTING_ENABLED = "false";
          GF_ANALYTICS_CHECK_FOR_UPDATES = "false";
          GF_ANALYTICS_CHECK_FOR_PLUGIN_UPDATES = "false";
          GF_ANALYTICS_FEEDBACK_LINKS_ENABLED = "false";
          # Suppress Grafana 13.3.0 poll-cycle warn spam when no app search manifests exist <https://github.com/grafana/grafana/issues/137058>
          GF_LOG_FILTERS = "search-manifest-watcher:error";
        };
      };
    };
  };
}
