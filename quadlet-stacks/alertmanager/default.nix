# Stack docs: <https://prometheus.io/docs/prometheus/latest/getting_started/>
{
  config,
  lib,
  pkgs,
  stackCommon,
  mkSettingsOption,
  ...
}:
with lib; let
  stack = "alertmanager";
  stackMain = "${stack}-main";
  stackNtfy = "${stack}-ntfy";
  stackMeta = {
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
    enable = mkEnableOption stackMeta.displayName;

    # renovate: datasource=docker depName=docker.io/prom/alertmanager
    imageVersion = mkOption {
      type = types.str;
      default = "v0.35.1";
      description = "The specific container image tag/version to deploy.";
    };

    settings = mkSettingsOption {
      format = yaml;
      fileName = "alertmanager.yml";
      description = ''
        Structured configuration settings for ${stackMeta.displayName}.
        Serialized to YAML and mounted via `stack-files`. Override with a custom path to supply an external file.

        <https://prometheus.io/docs/alerting/latest/configuration/>
      '';
    };

    ntfy = {
      enable =
        mkEnableOption "Forward to ntfy"
        // {
          default = stackCommon.ntfyUrl != null;
        };

      # renovate: datasource=docker depName=ghcr.io/alexbakker/alertmanager-ntfy
      imageVersion = mkOption {
        type = types.str;
        default = "1.2.1";
        description = "The specific container image tag/version to deploy.";
      };

      token = mkOption {
        type = types.nullOr types.path;
        default = null;
        example = config.sops.secrets."${stack}/ntfy_token".path;
        description = ''
          Path to a sensitive file (e.g., API key or cert) to be mounted into the container.
          Used as a config file for alertmanager-ntfy.
        '';
      };

      settings = mkSettingsOption {
        format = yaml;
        fileName = "config.yml";
        description = ''
          Structured configuration settings for alertmanager-ntfy.
          Serialized to YAML and mounted via `stack-files`. Override with a custom path to supply an external file.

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

    hmStacks.common.alertmanagerUrl = mkDefault appCfg.meta.internalUrl;

    hmStacks.${stack} = {
      settings = mkIf cfg.ntfy.enable (mkDefault (import ./settings-alertmanager.nix {inherit lib;}));
      ntfy.settings = mkIf cfg.ntfy.enable (mkDefault (import ./settings-ntfy.nix {inherit lib stackCommon;}));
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
          meta =
            stackMeta
            // {
              alertTier = mkDefault 5;
              port = mkDefault "9093";
              healthPath = mkDefault "/-/ready";
              healthConditions = mkDefault [
                "[STATUS] == 200"
                "[BODY] == OK"
              ];
              metricsPort = mkDefault "9093";
            };

          authelia-ext.enable = true;

          unitConfig = mkIf cfg.ntfy.enable {
            Wants = ["${stackNtfy}.service"];
            After = ["${stackNtfy}.service"];
          };

          stack-files = [
            "${cfg.settings}:${configDir}/alertmanager/alertmanager.yml"
          ];

          containerConfig = {
            image = "docker.io/prom/alertmanager:${cfg.imageVersion}";
            pod = "${stack}.pod";

            user = "1000:100";

            healthCmd = "wget -q -O /dev/null -T 3 -t 1 -Y off -nv http://127.0.0.1:${appCfg.meta.port}${appCfg.meta.healthPath}";

            volumes = [
              "${configDir}/alertmanager:/config:rw"
              "${dataDir}:/data:rw"
            ];

            exec = "--config.file=/config/alertmanager.yml --storage.path=/data";
          };
        };

        ${stackNtfy} = mkIf cfg.ntfy.enable {
          meta = {
            parent = stack;
            displayName = "${stackMeta.displayName} ntfy";
            description = "Forward alerts to ntfy";
          };

          unitConfig = mkIf (config.hmStacks.ntfy.enable or false) {
            Requires = ["ntfy.service"];
            After = ["ntfy.service"];
          };

          stack-files = [
            "${cfg.ntfy.settings}:${configDir}/ntfy/config.yml"
          ];

          stack-secrets = mkIf (cfg.ntfy.token != null) {
            "ntfy_auth" = {
              source = cfg.ntfy.token;
              target = "/run/secrets/ntfy_auth.yml";
            };
          };

          containerConfig = {
            image = "ghcr.io/alexbakker/alertmanager-ntfy:${cfg.ntfy.imageVersion}";
            pod = "${stack}.pod";

            healthCmd = null;

            volumes = [
              "${pkgs.tzdata}/share/zoneinfo:/usr/share/zoneinfo:ro"
              "${configDir}/ntfy:/etc/alertmanager-ntfy:ro"
            ];

            exec = "--configs /etc/alertmanager-ntfy/config.yml" + optionalString (cfg.ntfy.token != null) ",/run/secrets/ntfy_auth.yml";
          };
        };
      };
    };
  };
}
