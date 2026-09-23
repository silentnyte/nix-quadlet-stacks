# Stack docs: <https://prometheus.io/docs/prometheus/latest/getting_started/>
{
  config,
  lib,
  pkgs,
  stackCommon,
  ...
}:
with lib; let
  stack = "alertmanager";
  stackMain = "${stack}-main";
  stackNtfy = "${stack}-ntfy";
  stackMetadata = {
    displayName = "Alertmanager";
    group = "Observability";
    description = "Handles and routes alerts";
  };

  cfg = config.hmStacks.${stack};
  appCfg = config.virtualisation.quadlet.containers.${stackMain};
  dataDir = "${stackCommon.stacksDataDir}/${stack}";
  configDir = "${stackCommon.stacksConfigDir}/${stack}";

  yaml = pkgs.formats.yaml {};
in {
  options.hmStacks.${stack} = {
    enable = mkEnableOption stackMetadata.displayName;

    imageVersion = mkOption {
      type = types.str;
      default = "latest";
      description = "The specific container image tag/version to deploy.";
    };

    port = mkOption {
      type = types.str;
      default = "9093";
      description = "The internal container port exposed to the reverse proxy or network.";
    };

    settingsFile = mkOption {
      inherit (yaml) type;
      apply = yaml.generate "alertmanager.yml";
      description = ''
        Structured configuration settings for ${stackMetadata.displayName}.
        These values are serialized to YAML and provided to the container.

        <https://prometheus.io/docs/alerting/latest/configuration/>
      '';
    };

    ntfy = {
      enable =
        mkEnableOption "Forward to ntfy"
        // {
          default = stackCommon.ntfyUrl != null;
        };

      imageVersion = mkOption {
        type = types.str;
        default = "latest";
        description = "The specific container image tag/version to deploy.";
      };

      tokenFile = mkOption {
        type = types.nullOr types.path;
        default = null;
        example = config.sops.secrets."${stack}/ntfy_token".path;
        description = ''
          Path to a sensitive file (e.g., API key or cert) to be mounted into the container.
          Used as a config file for alertmanager-ntfy.
        '';
      };

      settingsFile = mkOption {
        inherit (yaml) type;
        apply = yaml.generate "config.yml";
        default = {};
        description = ''
          Structured configuration settings for alertmanager-ntfy.
          These values are serialized to YAML and provided to the container.

          <https://github.com/alexbakker/alertmanager-ntfy/blob/master/config.example.yml>
        '';
      };
    };
  };

  config = mkIf cfg.enable {
    assertions = [
      {
        assertion = cfg.ntfy.enable;
        message = "ntfy is not enabled.";
      }
    ];

    hmStacks.common.alertmanagerUrl = mkDefault appCfg.traefik-ext.internalUrl;

    hmStacks.${stack} = {
      settingsFile = mkIf cfg.ntfy.enable (mkDefault {
        route = {
          receiver = "ntfy";
          group_by = mkDefault ["alertname" "grafana_folder" "container_name"];
          group_wait = mkDefault "5m";
          group_interval = mkDefault "10m";
          repeat_interval = mkDefault "4h";
        };
        receivers = [
          {
            name = "ntfy";
            webhook_configs = [
              {
                url = "http://127.0.0.1:8000/hook";
              }
            ];
          }
        ];
      });

      ntfy.settingsFile = mkIf cfg.ntfy.enable {
        ntfy = {
          baseurl = stackCommon.ntfyUrl;
          notification = {
            topic = mkDefault "alertmanager";
            priority = mkDefault "default";
            templates = {
              title = mkDefault ''{{ if eq .Status "resolved" }}Resolved: {{ end }}{{ index .Annotations "summary" }}'';
              description = mkDefault ''{{ index .Annotations "description" }}'';
            };
          };
        };
      };
    };

    virtualisation.quadlet = {
      pods.${stack} = {
        unitConfig = mkIf (cfg.ntfy.enable && (config.hmStacks.ntfy.enable or false)) {
          Wants = ["ntfy.service"];
          After = ["ntfy.service"];
        };

        podConfig = {
          userns = "keep-id";
        };
      };

      containers = {
        ${stackMain} = {
          inherit stackMetadata;

          unitConfig = mkIf cfg.ntfy.enable {
            Wants = ["${stackNtfy}.service"];
            After = ["${stackNtfy}.service"];
          };

          stack-files = [
            "${cfg.settingsFile}:${configDir}/alertmanager/alertmanager.yml"
          ];

          containerConfig = {
            image = "docker.io/prom/alertmanager:${cfg.imageVersion}";
            pod = "${stack}.pod";

            user = "1000:100";

            volumes = [
              "${configDir}/alertmanager:/config:rw"
              "${dataDir}:/data:rw"
            ];

            exec = "--config.file=/config/alertmanager.yml --storage.path=/data";
          };

          traefik-ext = {
            enable = true;
            inherit (cfg) port;
            subdomain = stack;
            internalHost = stack;
          };

          alloy-ext = {
            metricsPort = cfg.port;
          };

          homepage-ext = {
            enable = true;
            icon = "alertmanager.png";
          };

          gatus-ext = {
            enable = true;
            endpoint = "/-/ready";
            conditions = [
              "[STATUS] == 200"
              "[BODY] == OK"
            ];
          };
        };

        ${stackNtfy} = mkIf cfg.ntfy.enable {
          unitConfig = mkIf (config.hmStacks.ntfy.enable or false) {
            Requires = ["ntfy.service"];
            After = ["ntfy.service"];
          };

          stack-files =
            [
              "${cfg.ntfy.settingsFile}:${configDir}/ntfy/config.yml"
            ]
            ++ optional (cfg.ntfy.tokenFile != null) "${cfg.ntfy.tokenFile}:${configDir}/ntfy/auth.yml";

          containerConfig = {
            image = "ghcr.io/alexbakker/alertmanager-ntfy:${cfg.ntfy.imageVersion}";
            pod = "${stack}.pod";

            volumes = [
              "${pkgs.tzdata}/share/zoneinfo:/usr/share/zoneinfo:ro"
              "${configDir}/ntfy:/etc/alertmanager-ntfy:ro"
            ];

            exec = "--configs /etc/alertmanager-ntfy/config.yml" + optionalString (cfg.ntfy.tokenFile != null) ",/etc/alertmanager-ntfy/auth.yml";
          };
        };
      };
    };
  };
}
