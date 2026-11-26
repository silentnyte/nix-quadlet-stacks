# Stack docs: <https://nodered.org/docs/>
{
  config,
  lib,
  pkgs,
  stackCommon,
  mkSettingsOption,
  linesFormat,
  ...
}:
with lib; let
  stack = "node-red";
  stackMeta = {
    displayName = "Node-RED";
    group = "Automation";
    description = "Flow-based low-code programming for event-driven applications";
  };

  cfg = config.hmStacks.${stack};
  dataDir = "${stackCommon.stacksDataDir}/${stack}";

  cleanupOidcScript = pkgs.writeShellApplication {
    name = "node-red-cleanup-oidc";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.gnugrep
      pkgs.gnused
    ];
    text = ''
      rm -f "${dataDir}/nix-oidc-auth.js"
      if [ -f "${dataDir}/settings.js" ] && grep -q "^// BEGIN NIX OIDC$" "${dataDir}/settings.js"; then
        sed -i '/^\/\/ BEGIN NIX OIDC$/,/^\/\/ END NIX OIDC$/d' "${dataDir}/settings.js"
      fi
    '';
  };
in {
  imports = [./oidc.nix];

  options.hmStacks.${stack} = {
    enable = mkEnableOption stackMeta.displayName;

    # renovate: datasource=docker depName=docker.io/nodered/node-red
    imageVersion = mkOption {
      type = types.str;
      default = "5.0.9";
      description = "The specific container image tag/version to deploy.";
    };

    enableProjects = mkOption {
      type = types.bool;
      default = false;
      description = "Whether to enable the Node-RED projects feature (Git integration).";
    };

    credentialSecret = mkOption {
      type = types.nullOr types.path;
      default = null;
      example = config.sops.secrets."${stack}/credential_secret".path;
      description = "Path to the secret file containing the Node-RED credential encryption key (NODE_RED_CREDENTIAL_SECRET).";
    };

    settings = mkSettingsOption {
      format = linesFormat;
      fileName = "settings.js";
      default = null;
      description = "Optional configuration content or path for custom settings.js configuration file.";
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
    virtualisation.quadlet.containers.${stack} = {
      meta =
        stackMeta
        // {
          port = mkDefault "1880";
          healthPath = mkDefault "/";
        };

      stack-files =
        optional (cfg.settings != null) "${cfg.settings}:${dataDir}/settings.js";

      serviceConfig.ExecStartPre = mkIf (!cfg.oidc.enable) (mkAfter [
        (getExe cleanupOidcScript)
      ]);

      stack-secrets = optionalAttrs (cfg.credentialSecret != null) {
        "credential_secret" = {
          source = cfg.credentialSecret;
          type = "env";
          target = "NODE_RED_CREDENTIAL_SECRET";
        };
      };

      containerConfig = {
        image = "docker.io/nodered/node-red:${cfg.imageVersion}";

        userns = "keep-id";
        user = "1000:100";

        healthCmd = "node /healthcheck.js";

        volumes = [
          "${dataDir}:/data:rw"
        ];

        environments = {
          FLOWS = "flows.json";
          NODE_RED_ENABLE_PROJECTS = boolToString cfg.enableProjects;
        };
      };
    };
  };
}
