# Stack docs: <https://opentelemetry.io/docs/collector/>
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
  stack = "otelcol-contrib";
  stackMeta = {
    displayName = "OTel Collector";
    group = "Observability";
    description = "Collects and routes telemetry data.";
  };

  cfg = config.hmStacks.${stack};
  configDir = "${stackCommon.stacksConfigDir}/${stack}";

  yaml = pkgs.formats.yaml {};
in {
  options.hmStacks.${stack} = {
    enable = mkEnableOption stackMeta.displayName;

    # renovate: datasource=docker depName=docker.io/otel/opentelemetry-collector-contrib
    imageVersion = mkOption {
      type = types.str;
      default = "0.167.0";
      description = "The specific container image tag/version to deploy.";
    };

    settings = mkSettingsOption {
      format = yaml;
      fileName = "config.yaml";
      description = ''
        Structured configuration settings for ${stackMeta.displayName}.
        Serialized to YAML and mounted via `stack-files`. Override with a custom path to supply an external file.

        <https://opentelemetry.io/docs/collector/configuration/>
      '';
    };

    openobserveToken = mkOption {
      type = types.path;
      example = config.sops.secrets."openobserve/admin_password_base64".path;
      description = "Path to the base64-encoded OpenObserve admin password secret file.";
    };
  };

  config = mkIf cfg.enable {
    hmStacks.${stack}.settings = mkDefault (
      import ./settings-config.nix {inherit lib stackCommon config;}
    );

    virtualisation.quadlet.containers.${stack} = {
      meta =
        stackMeta
        // {
          socketProxy = mkDefault true;
          icon = mkDefault "opentelemetry";
        };

      stack-secrets = {
        "openobserve_token" = {
          source = cfg.openobserveToken;
          type = "env";
          target = "ADMIN_PASSWORD_BASE64";
        };
      };

      stack-files = [
        "${cfg.settings}:${configDir}/config.yaml"
      ];

      socket-proxy-ext.permissions = {
        GET = with config.hmStacks.socket-proxy.sections; [
          containers
        ];
      };

      unitConfig = {
        Wants =
          (optional config.hmStacks.socket-proxy.enable "socket-proxy.service")
          ++ ["openobserve.service"];
        After =
          (optional config.hmStacks.socket-proxy.enable "socket-proxy.service")
          ++ ["openobserve.service"];
      };

      containerConfig = {
        image = "docker.io/otel/opentelemetry-collector-contrib:${cfg.imageVersion}";

        healthCmd = null;

        volumes = [
          "${configDir}:/etc/otelcol-contrib:rw"
          "/var/log/journal:/var/log/journal:ro" # Persistent logs (Read-Only)
          "/run/log/journal:/run/log/journal:ro" # Temporary logs (Read-Only)
          "/run/systemd/journal:/run/systemd/journal:ro" # Runtime logs/socket (Read-Only)
          "/etc/machine-id:/etc/machine-id:ro" # Machine ID (Read-Only)
        ];

        environments = {
          OTEL_RESOURCE_ATTRIBUTES = "host.name=${systemInfo.hostName},service.name=podman-metrics";
          # ADMIN_PASSWORD_BASE64 is set in stack-secrets
        };

        # exec = "--config=/etc/otelcol-contrib/config.yaml";
      };

      homepage-ext.hideVisitURL = true;
    };
  };
}
