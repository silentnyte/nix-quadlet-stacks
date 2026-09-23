# Stack docs: <https://grafana.com/docs/grafana/latest/>
{
  config,
  lib,
  pkgs,
  systemInfo,
  stackCommon,
  ...
}:
with lib; let
  stack = "grafana";
  stackMetadata = {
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

    settingsFile = mkOption {
      inherit (ini) type;
      apply = ini.generate "grafana.ini";
      description = ''
        Structured configuration settings for ${stackMetadata.displayName}.
        These values are serialized to INI and provided to the container.

        <https://grafana.com/docs/grafana/latest/setup-grafana/configure-grafana/>
      '';
    };

    settingsDatasourcesFile = mkOption {
      inherit (yaml) type;
      apply = yaml.generate "datasources.yaml";
      description = ''
        Grafana datasources (datasources.yaml).
        <https://grafana.com/docs/grafana/latest/administration/provisioning/#data-sources>
      '';
    };

    settingsDashboardProviderFile = mkOption {
      inherit (yaml) type;
      apply = yaml.generate "dashboard_provider.yaml";
      description = ''
        Grafana dashboard provider configuration.
        <https://grafana.com/docs/grafana/latest/administration/provisioning/#dashboards>
      '';
    };

    settingsAlertingFile = mkOption {
      inherit (yaml) type;
      apply = yaml.generate "alerting.yaml";
      description = ''
        Grafana alerting rules (alerting.yaml).
        <https://grafana.com/docs/grafana/latest/administration/provisioning/#alerting>
      '';
      default = {apiVersion = 1;};
    };

    settingsPluginsFile = mkOption {
      inherit (yaml) type;
      apply = yaml.generate "plugins.yaml";
      description = ''
        Grafana plugins provisioning configuration (plugins.yaml).
        <https://grafana.com/docs/grafana/latest/administration/provisioning/#plugins>
      '';
      default = {
        apiVersion = 1;
        apps = [];
      };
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
    hmStacks.common.grafanaUrl = mkDefault appCfg.traefik-ext.url;

    hmStacks.${stack} = {
      settingsFile = mkDefault (
        recursiveUpdate
        (import ./settings-grafana.nix lib cfg)
        (optionalAttrs config.hmStacks.traefik.enable {
          server.root_url = appCfg.traefik-ext.url;
        })
      );
      settingsDatasourcesFile = mkDefault (import ./settings-datasources.nix lib stackCommon);
      settingsDashboardProviderFile = mkDefault (import ./settings-dashboard-provider.nix "/var/lib/grafana/dashboards");
      settingsAlertingFile = mkIf (stackCommon.alertmanagerUrl != null) (mkDefault (import ./settings-alerting.nix appCfg stackCommon));
    };

    virtualisation.quadlet.containers.${stack} = {
      inherit stackMetadata;

      stack-secrets = {
        "admin_password" = {source = cfg.adminPassword;};
      };

      stack-files =
        [
          "${cfg.settingsFile}:${configDir}/grafana.ini"
          "${cfg.settingsDatasourcesFile}:${configDir}/provisioning/datasources/datasources.yaml"
          "${cfg.settingsAlertingFile}:${configDir}/provisioning/alerting/alerting.yaml"
          "${cfg.settingsPluginsFile}:${configDir}/provisioning/plugins/plugins.yaml"
        ]
        ++ optional (cfg.dashboards != {}) "${cfg.settingsDashboardProviderFile}:${configDir}/provisioning/dashboards/dashboard_provider.yaml"
        ++ (flatten (mapAttrsToList (
            stackName: dashboardList:
              map (dashboard: "${dashboard}:${dataDir}/dashboards/${stackName}-${baseNameOf dashboard}") dashboardList
          )
          cfg.dashboards));

      containerConfig = {
        image = "docker.io/grafana/grafana:${cfg.imageVersion}";

        userns = "keep-id";
        user = "1000:100";

        volumes = [
          "${dataDir}:/var/lib/grafana:rw"
          "${configDir}:/etc/grafana:rw"
        ];

        environments = {
          GF_LOG_LEVEL = "warn";
          GF_AUTH_DISABLE_LOGIN_FORM = mkIf (!cfg.oidc.enable) "true";
          GF_PLUGINS_PREINSTALL_AUTO_UPDATE = "false";
          GF_INSTALL_PLUGINS = mkIf (cfg.plugins != []) (concatStringsSep "," cfg.plugins);
        };
      };

      traefik-ext = {
        enable = true;
        inherit (cfg) port;
      };

      homepage-ext = {
        enable = true;
      };

      gatus-ext = {
        enable = true;
        endpoint = "/api/health";
        conditions = [
          "[STATUS] == 200"
          "[BODY].database == ok"
        ];
      };
    };
  };
}
