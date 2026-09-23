# Stack docs: <https://opentelemetry.io/docs/collector/>
{
  config,
  lib,
  pkgs,
  systemInfo,
  stackCommon,
  ...
}:
with lib; let
  stack = "otelcol-contrib";
  stackMetadata = {
    displayName = "OTel Collector";
    group = "Observability";
    description = "Collects and routes telemetry data.";
  };

  cfg = config.hmStacks.${stack};
  configDir = "${stackCommon.stacksConfigDir}/${stack}";

  yaml = pkgs.formats.yaml {};
in {
  imports = [
    (import ../docker-socket-proxy/mkSocketProxyOptionModule.nix {
      inherit stack;
      targetLocation = "/var/run/docker.sock";
    })
  ];

  options.hmStacks.${stack} = {
    enable = mkEnableOption stackMetadata.displayName;

    imageVersion = mkOption {
      type = types.str;
      default = "latest";
      description = "The specific container image tag/version to deploy.";
    };

    settingsFile = mkOption {
      inherit (yaml) type;
      apply = yaml.generate "config.yml";
      description = ''
        Structured configuration settings for ${stackMetadata.displayName}.
        These values are serialized to YAML and provided to the container.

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
    hmStacks.${stack}.settingsFile = mkDefault (
      import ./settings-config.nix lib stackCommon config.hmStacks.podman-exporter
    );

    virtualisation.quadlet.containers.${stack} = {
      inherit stackMetadata;

      stack-secrets = {
        "openobserve_token" = {
          source = cfg.openobserveToken;
          type = "env";
          target = "ADMIN_PASSWORD_BASE64";
        };
      };

      stack-files = [
        "${cfg.settingsFile}:${configDir}/config.yaml"
      ];

      unitConfig = {
        Wants = concatStringsSep " " (
          (optional config.hmStacks.docker-socket-proxy.enable "docker-socket-proxy.service")
          "openobserve.service"
        );
        After = concatStringsSep " " (
          (optional config.hmStacks.docker-socket-proxy.enable "docker-socket-proxy.service")
          "openobserve.service"
        );
      };

      containerConfig = {
        image = "docker.io/otel/opentelemetry-collector-contrib:${cfg.imageVersion}";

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

      traefik-ext = {
        enable = false;
      };

      homepage-ext = {
        enable = true;
        icon = "https://cdn.jsdelivr.net/gh/selfhst/icons@main/png/opentelemetry.png";
        hideVisitURL = true;
      };

      gatus-ext = {
        enable = true;
      };
    };
  };
}
