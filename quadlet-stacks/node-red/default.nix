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

  seedSettingsJs = pkgs.writeText "settings.js" ''
    module.exports = {
      flowFile: "flows.json",
      flowFilePretty: true,
      uiPort: process.env.PORT || 1880,
      diagnostics: {
        enabled: true,
        ui: true
      },
      runtimeState: {
        enabled: false,
        ui: false
      },
      logging: {
        console: {
          level: "info",
          metrics: false,
          audit: false
        }
      },
      editorTheme: {
        projects: {
          enabled: false
        },
        tours: false
      }
    };
  '';

  seedSettingsScript = pkgs.writeShellApplication {
    name = "node-red-seed-settings";
    runtimeInputs = [pkgs.coreutils];
    text = ''
      SETTINGS="${dataDir}/settings.js"
      if [ ! -f "$SETTINGS" ]; then
        install -D -m 0640 "${seedSettingsJs}" "$SETTINGS"
      fi
    '';
  };

  # Node-RED does not read NODE_RED_CREDENTIAL_SECRET automatically; wire it into settings.js
  provisionCredentialSecretScript = pkgs.writeShellApplication {
    name = "node-red-provision-credential-secret";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.gnugrep
      pkgs.gnused
    ];
    text = ''
      SETTINGS="${dataDir}/settings.js"
      if grep -q "^// BEGIN NIX CREDENTIAL SECRET$" "$SETTINGS"; then
        sed -i '/^\/\/ BEGIN NIX CREDENTIAL SECRET$/,/^\/\/ END NIX CREDENTIAL SECRET$/d' "$SETTINGS"
      fi
      cat <<'EOF' >> "$SETTINGS"
      // BEGIN NIX CREDENTIAL SECRET
      module.exports.credentialSecret = process.env.NODE_RED_CREDENTIAL_SECRET;
      // END NIX CREDENTIAL SECRET
      EOF
    '';
  };

  cleanupCredentialSecretScript = pkgs.writeShellApplication {
    name = "node-red-cleanup-credential-secret";
    runtimeInputs = [
      pkgs.gnugrep
      pkgs.gnused
    ];
    text = ''
      SETTINGS="${dataDir}/settings.js"
      if [ -f "$SETTINGS" ] && grep -q "^// BEGIN NIX CREDENTIAL SECRET$" "$SETTINGS"; then
        sed -i '/^\/\/ BEGIN NIX CREDENTIAL SECRET$/,/^\/\/ END NIX CREDENTIAL SECRET$/d' "$SETTINGS"
      fi
    '';
  };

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
      default = "5.0.12";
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

      # Run after stack-files (1000) and before oidc.nix (mkAfter / 1500) so settings.js exists before wiring blocks
      serviceConfig.ExecStartPre = mkOrder 1400 (
        optional (cfg.oidc.enable || cfg.credentialSecret != null) (getExe seedSettingsScript)
        ++ [
          (getExe (
            if cfg.credentialSecret != null
            then provisionCredentialSecretScript
            else cleanupCredentialSecretScript
          ))
        ]
        ++ optional (!cfg.oidc.enable) (getExe cleanupOidcScript)
      );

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
