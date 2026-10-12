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
  stackMeta = {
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
  # utils = pkgs.callPackage ../../lib {inherit config;};
in {
  imports = [
    # Uncomment when this stack needs SSO via Authelia:
    # ./oidc.nix
  ];

  options.hmStacks.${stack} = {
    enable = mkEnableOption stackMeta.displayName;

    imageVersion = mkOption {
      type = types.str;
      default = "latest";
      description = "The specific container image tag/version to deploy.";
    };

    # Remove if the application does not require bootstrapping or an initial admin user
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
        Structured configuration settings for ${stackMeta.displayName}.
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
      # server.port = appCfg.meta.port;
    };

    virtualisation.quadlet.containers.${stack} = {
      # meta encapsulates operational & dashboard metadata.
      # Setting port and healthPath auto-enables traefik-ext, homepage-ext, gatus-ext, and alloy-ext.
      # mkDefault allows consumers in stacks-vops.nix to override with direct assignments.
      meta =
        stackMeta
        // {
          port = mkDefault "12345";
          # icon = "<icon-slug>"; # Defaults to stack name without extension
          # subdomain = stack; # Defaults to stack name
          # expose = false; # true for public internet, false for LAN/VPN
          # socketProxy = true; # Uncomment if container needs Docker/Podman socket access
          healthPath = mkDefault "/health";
          # healthConditions = [ "[STATUS] == 200" ];
          # metricsPort = "9090"; # Uncomment if Prometheus metrics scraping is supported
        };

      # Uncomment if container requires a custom socket path (defaults to /var/run/docker.sock):
      # socket-proxy-ext.targetLocation = "/run/podman/podman.sock";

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

        # Container Permissions (see .agents/rules/container-permissions.md):
        # - Default rootless (no userns): for images running as root internally (Traefik, Gatus) or S6/LSIO
        # - Keep-id non-root: if image enforces a non-root user (Grafana, Prometheus, n8n), set BOTH:
        # userns = "keep-id";
        # user = "1000:100";

        # Set to the appropriate health check command
        # healthCmd = "wget -q -O /dev/null -T 3 -t 1 -Y off -nv http://127.0.0.1:${appCfg.meta.port}${appCfg.meta.healthPath}";
        # healthCmd = "curl -fsS -o /dev/null --connect-timeout 2 --max-time 3 --noproxy '*' http://127.0.0.1:${appCfg.meta.port}${appCfg.meta.healthPath}";
        # healthCmd = null;
        # healthInterval = "60s";

        volumes = [
          "${dataDir}:/data:rw"
          "${configDir}:/etc/app:rw"
        ];

        environments = {
          SECRET_FILE = "/run/secrets/secret_file";
          # LOKI_URL = stackCommon.lokiUrl;
          # APP_URL = appCfg.meta.externalUrl;
          # INTERNAL_URL = appCfg.meta.internalUrl;
        };
      };

      # --- Integration extensions (optional overrides) ---
      # Note: traefik-ext, homepage-ext, and gatus-ext are already auto-configured
      # by `meta`. Only specify them below if you need container-specific customizations.

      # Protect this route with Authelia ForwardAuth
      # authelia-ext.enable = true;

      # Homepage custom widget override (optional)
      homepage-ext = {
        widget = mkDefault {
          type = "template";
        };
      };
    };
  };
}
