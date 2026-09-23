# Stack docs: <https://openobserve.ai/docs/>
{
  config,
  lib,
  pkgs,
  systemInfo,
  stackCommon,
  ...
}:
with lib; let
  stack = "openobserve";
  stackMetadata = {
    displayName = "OpenObserve";
    group = "Observability";
    description = "Stores, visualizes and analyzes telemetry data.";
  };

  cfg = config.hmStacks.${stack};
  appCfg = config.virtualisation.quadlet.containers.${stack};
  dataDir = "${stackCommon.stacksDataDir}/${stack}";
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
      default = "5080";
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
      description = "Path to the OpenObserve root user password secret file (ZO_ROOT_USER_PASSWORD).";
    };

    adminPasswordBase64 = mkOption {
      type = types.path;
      example = config.sops.secrets."${stack}/admin_password_base64".path;
      description = "Path to the base64-encoded admin password secret file (ADMIN_PASSWORD_BASE64).";
    };

    settingsAlertTemplatesFile = mkOption {
      type = types.listOf types.path;
      default = [./provision/alert-template-ntfy.json];
      description = ''
        List of OpenObserve alert template JSON files to provision.
        These templates define the format of alert notifications.

        <https://openobserve.ai/docs/user-guide/management/templates/>
      '';
    };

    settingsAlertDestinationsFile = mkOption {
      type = types.listOf types.path;
      default = [./provision/alert-destination-ntfy.json];
      description = ''
        List of OpenObserve alert destination JSON files to provision.
        These define where notifications are sent (e.g., Slack, ntfy).

        <https://openobserve.ai/docs/user-guide/management/alert-destinations/>
      '';
    };

    settingsAlertsFile = mkOption {
      type = types.listOf types.path;
      default = [./provision/alert-warn-error-logs.json];
      description = ''
        List of OpenObserve alert JSON files to provision.
        These define the conditions that trigger notifications and link them to destinations.

        <https://openobserve.ai/docs/user-guide/alerts/alert-conditions/>
      '';
    };

    openobserveDashboards = mkOption {
      type = types.listOf types.path;
      default = [];
      description = ''
        List of OpenObserve dashboard JSON files to provision for this stack.

        <https://openobserve.ai/docs/user-guide/dashboards/>
      '';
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
              if (stackCfg ? enable && stackCfg.enable && stackCfg ? openobserveDashboards)
              then stackCfg.openobserveDashboards
              else []
          )
          config.hmStacks
        );
      description = "Attribute set of stack names to their dashboard JSON files";
    };

    organization = mkOption {
      type = types.str;
      default = "default";
      description = "The OpenObserve organization name.";
    };

    enableConfigProvisioning = mkEnableOption "Automatic configuration provisioning for OpenObserve (dashboards, alert templates, alert destinations)";
  };

  config = mkIf cfg.enable {
    hmStacks.common.openobserveUrl = mkDefault appCfg.traefik-ext.internalUrl;

    # TODO(openobserve): should this use an optional pod?
    virtualisation.quadlet.containers = {
      ${stack} = {
        inherit stackMetadata;

        unitConfig = mkIf (config.hmStacks.ntfy.enable or false) {
          Wants = "ntfy.service";
          After = "ntfy.service";
        };

        stack-secrets = mkMerge [
          {
            "zo_root_user_password" = {
              source = cfg.adminPassword;
              type = "env";
              target = "ZO_ROOT_USER_PASSWORD";
            };
            # FIXME (openobserve): admin password should be changed to root password and a new token is needed
            "admin_password_base64" = {
              source = cfg.adminPasswordBase64;
              type = "env";
              target = "ADMIN_PASSWORD_BASE64";
            };
          }
          (mkIf (stackCommon.ntfyUrl != null && config.hmStacks.ntfy.ntfyAdminToken or null != null) {
            "ntfy_admin_token" = {
              source = config.hmStacks.ntfy.ntfyAdminToken;
              type = "env";
              target = "NTFY_ADMIN_TOKEN";
            };
          })
        ];

        containerConfig =
          {
            # image = "public.ecr.aws/zinclabs/openobserve:${cfg.imageVersion}"; # OSS verion
            image = "public.ecr.aws/zinclabs/openobserve-enterprise:${cfg.imageVersion}"; # Enterprise verion
            # userns = "keep-id";
            # user = "1000:100";

            publishPorts = [
              # Web UI and ingestion APIs (HTTP)
              "${cfg.port}:5080"
              # Syslog ingestion (UDP/TCP, optional)
              "514:514/udp"
              "514:514/tcp"
            ];

            volumes = [
              "${dataDir}:/data:rw"
            ];

            # <https://openobserve.ai/docs/environment-variables/>
            environments = {
              ZO_ROOT_USER_EMAIL = cfg.adminUser.email;
              # ZO_ROOT_USER_PASSWORD is injected via stack-secrets (env type)
              # ADMIN_PASSWORD_BASE64 is injected via stack-secrets (env type)
              # NTFY_ADMIN_TOKEN is injected via stack-secrets (env type)
              ZO_WEB_URL = appCfg.traefik-ext.url;
              ZO_SSRF_ALLOW_LOOPBACK = "true";
              ZO_USAGE_REPORTING_ENABLED = "false";
              ZO_TELEMETRY = "false";
              ZO_METRICS_REPORT_INTERVAL = "15s";
              ZO_COMPACT_DATA_RETENTION_DAYS = "14";
              # Limit MemTable size for ingester to 128MB
              ZO_MAX_FILE_SIZE_IN_MEMORY = "128";
              # Limit the threads num for compactor to 1
              ZO_FILE_MOVE_THREAD_NUM = "1";
              # Limit query cache for querier to 256MB
              ZO_MEMORY_CACHE_MAX_SIZE = "256";
              ZO_MEMORY_CACHE_ENABLED = "false";
              # Limit query engine memory to 256MB
              ZO_MEMORY_CACHE_DATAFUSION_MAX_SIZE = "256";
              O2_AUDIT_ENABLED = "false";
              RUST_LOG = "warn";
            };
          }
          // lib.optionalAttrs config.hmStacks.traefik.enable {
            networks = ["${config.hmStacks.traefik.network.name}:ip=${config.hmStacks.traefik.network.subnet}.15"];
          };

        traefik-ext = {
          enable = true;
          inherit (cfg) port;
        };

        homepage-ext = {
          enable = true;
          icon = "open-observe.png";
        };

        gatus-ext.enable = true;
      };

      # Configuration provisioning container (oneshot)
      # Provisions dashboards, alert templates, and alert destinations
      openobserve-config-provisioner = mkIf cfg.enableConfigProvisioning {
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = "no";
          Restart = "no"; # Override the default "always" from stack-defaults.nix
        };

        unitConfig = {
          Requires = "openobserve.service";
          After = "openobserve.service";
        };

        stack-secrets = mkMerge [
          {
            "zo_root_user_password" = {
              source = cfg.adminPassword;
              type = "env";
              target = "ZO_ROOT_USER_PASSWORD";
            };
            "admin_password_base64" = {
              source = cfg.adminPasswordBase64;
              type = "env";
              target = "ADMIN_PASSWORD_BASE64";
            };
          }
          (mkIf (stackCommon.ntfyUrl != null && config.hmStacks.ntfy.ntfyAdminToken or null != null) {
            "ntfy_admin_token" = {
              source = config.hmStacks.ntfy.ntfyAdminToken;
              type = "env";
              target = "NTFY_ADMIN_TOKEN";
            };
          })
        ];

        containerConfig = let
          provisioningScript = pkgs.callPackage ./provision/provision-config.nix {
            dashboards = flatten (attrValues cfg.dashboards);
            alertTemplates = cfg.settingsAlertTemplatesFile;
            alertDestinations = cfg.settingsAlertDestinationsFile;
            alerts = cfg.settingsAlertsFile;
            url = appCfg.traefik-ext.internalUrl;
            inherit (cfg) organization;
          };
        in {
          image = "docker.io/alpine:latest";

          # passthrough log driver avoids the default double-logging where both
          # conmon and the podman parent process forward container stdout to the journal
          logDriver = "passthrough";

          volumes = [
            "${provisioningScript}:/provisioning:rw"
          ];

          environments = {
            ZO_ROOT_USER_EMAIL = cfg.adminUser.email;
            NTFY_URL = stackCommon.ntfyUrl;
            # ZO_ROOT_USER_PASSWORD is injected via stack-secrets (env type)
            # ADMIN_PASSWORD_BASE64 is injected via stack-secrets (env type)
          };

          # Run the provisioning script (dependencies are installed within the script)
          exec = "sh /provisioning/bin/run-provisioning";
        };

        traefik-ext = {
          enable = false;
        };

        homepage-ext = {
          enable = false;
        };
      };
    };
  };
}
