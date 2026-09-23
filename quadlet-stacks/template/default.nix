# Stack docs: <https://example.com/docs>
{
  config,
  lib,
  pkgs,
  systemInfo, # Remove if host metadata (domain, adminUser.email) is not needed
  stackCommon,
  ...
}:
with lib; let
  stack = "<stack-name>";
  # stackMain = "${stack}-main"; # Only needed for pods
  # stackDb   = "${stack}-db";   # Only needed for pods
  stackMetadata = {
    displayName = "<Display Name>";
    group = "<Category>";
    description = "Provides a baseline template for new stacks";
  };

  cfg = config.hmStacks.${stack};
  # appCfg = config.virtualisation.quadlet.containers.${stack};
  dataDir = "${stackCommon.stacksDataDir}/${stack}";
  configDir = "${stackCommon.stacksConfigDir}/${stack}";
  # mediaDir = "${stackCommon.stacksMediaDir}/${stack}"; # Enable if media storage is needed

  # Format helpers (only if generating config files)
  yaml = pkgs.formats.yaml {};
  # Utility library
  # utils = pkgs.callPackage ../../lib/utils.nix {inherit config;};
in {
  imports = [
    # Uncomment when this stack needs SSO via Authelia:
    # ./oidc.nix

    # Uncomment when this stack needs access to the Docker/Podman socket:
    # (import ../docker-socket-proxy/mkSocketProxyOptionModule.nix {
    #   inherit stack;
    #   targetLocation = "/run/podman/podman.sock";
    # })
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
      default = "12345";
      description = "The internal container port exposed to the reverse proxy or network.";
    };

    adminUser = mkOption {
      type = types.attrs;
      default = systemInfo.adminUser;
      description = "The administrative user record for initial setup or authentication.";
    };

    # --- Secret file paths (set by consumer via sops-nix) ---
    # Note: Do not append "File" to the end of secret option names.
    secret = mkOption {
      type = types.path;
      example = config.sops.secrets."${stack}/service_token".path;
      description = "Path to a sensitive file (e.g., API key or cert) to be mounted into the container.";
    };

    secretEnv = mkOption {
      type = types.path;
      example = config.sops.secrets."${stack}/service_env".path;
      description = "Path to an environment file (sh format) containing secret variables.";
    };

    # --- Generated config file ---
    # Declares a structured Nix attrset that is automatically serialized to YAML.
    # Set the default in the config block below with `mkDefault { ... }`.
    # Reference the generated path in stack-files as `cfg.settingsFile`.
    settingsFile = mkOption {
      inherit (yaml) type;
      apply = yaml.generate "config.yaml";
      description = ''
        Structured configuration settings for ${stackMetadata.displayName}.
        These values are serialized to YAML and provided to the container.

        <https://example.com/docs/configuration>
      '';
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
    # Set default config (can be overridden by consumer via lib.mkForce).
    # Replace with a settings-<name>.nix helper for complex configs:
    #   hmStacks.${stack}.settingsFile = mkDefault (import ./settings-config.nix {inherit lib cfg appCfg;});
    hmStacks.${stack}.settingsFile = mkDefault {
      # server.host = "0.0.0.0";
      # server.port = cfg.port;
    };

    virtualisation.quadlet.containers.${stack} = {
      inherit stackMetadata;

      unitConfig = {
        # Depend on another service (e.g., a database or auth provider)
        # Wants = [ "other-service.service" ];
        # After = [ "other-service.service" ];
      };

      stack-files = [
        "${cfg.settingsFile}:${configDir}/config.yaml"
      ];

      stack-secrets = {
        "secret_file" = {source = cfg.secret;};

        "secret_env" = {
          source = cfg.secretEnv;
          type = "env";
          target = "SECRET_ENV";
        };
      };

      containerConfig = {
        image = "docker.io/<org>/<image>:${cfg.imageVersion}";

        # User namespace — use when mapping volumes owned by your user
        # userns = "keep-id:uid=1000,gid=100";

        volumes = [
          "${dataDir}:/data:rw"
          "${configDir}:/etc/app:rw"
        ];

        environments = {
          SECRET_FILE = "/run/secrets/secret_file";
          # LOKI_URL = stackCommon.lokiUrl;
          # APP_URL = appCfg.traefik-ext.url;
        };
      };

      # --- Integration extensions ---

      # Traefik reverse proxy (traefik-ext.nix handles all label generation)
      traefik-ext = {
        enable = true;
        inherit (cfg) port;
        # subdomain = stack;    # Defaults to "${stack}.domain.com"
        # internalHost = stack; # Only needed for pods
        # expose = false;       # Defaults to false = private network only, true = public internet
      };

      alloy-ext = {
        metricsPort = cfg.port;
      };

      # Protect this route with Authelia ForwardAuth
      # authelia-ext.enable = true;

      # Homepage dashboard tile
      homepage-ext = {
        enable = true;
        # displayName, group, description are inherited from stackMetadata
        # icon = "${stack}.png";  # Defaults to "${stack}.png"
        # Use this to redirect to grafana dashboard, defaults to false
        # hideVisitURL = stackCommon.grafanaUrl == null;
        # href = if stackCommon.grafanaUrl != null then "${stackCommon.grafanaUrl}/d/${stack}" else "";
        widget = mkDefault {
          type = "template";
          # url = appCfg.traefik-ext.internalUrl; # Defaults to appCfg.traefik-ext.internalUrl
        };
      };

      # Gatus health monitor
      gatus-ext = {
        enable = true;
        # displayName, group, description are inherited from stackMetadata
        # baseUrl = appCfg.traefik-ext.internalUrl; # Defaults to appCfg.traefik-ext.internalUrl
        endpoint = "/health";
        conditions = ["[STATUS] == 200"];
      };
    };
  };
}
