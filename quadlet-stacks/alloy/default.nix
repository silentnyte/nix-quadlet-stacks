# Stack docs: <https://grafana.com/docs/alloy/latest/>
{
  config,
  osConfig,
  lib,
  pkgs,
  systemInfo,
  stackCommon,
  ...
}:
with lib; let
  stack = "alloy";
  stackMetadata = {
    displayName = "Alloy";
    group = "Observability";
    description = "Collects, processes, and routes telemetry data";
  };

  cfg = config.hmStacks.${stack};
  dataDir = "${stackCommon.stacksDataDir}/${stack}";
  configDir = "${stackCommon.stacksConfigDir}/${stack}";
in {
  imports = [
    (import ../docker-socket-proxy/mkSocketProxyOptionModule.nix {
      inherit stack;
      targetLocation = "/run/podman/podman.sock";
    })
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

    openobserveToken = mkOption {
      type = types.path;
      example = config.sops.secrets."${stack}/openobserve_token".path;
      description = "Path to a sensitive file (e.g., API key or cert) to be mounted into the container.";
    };

    settingsFile = mkOption {
      type = types.lines;
      apply = pkgs.writeText "config.alloy";
      description = ''
        Structured configuration settings for ${stackMetadata.displayName}.
        These values are serialized and provided to the container.

        <https://grafana.com/docs/alloy/latest/configure/>
      '';
    };
  };

  config = mkIf cfg.enable (let
    # Compute list of container names that actually have logging enabled
    loggingContainerNames = mapAttrsToList (containerName: _c: containerName) (
      filterAttrs (
        _: container: container.alloy-ext.loggingEnable
      )
      config.virtualisation.quadlet.containers
    );

    # Create a regex to match only the precisely explicitly enabled containers
    loggingContainerRegex =
      if loggingContainerNames == []
      then "_NONE_ENABLED_"
      else builtins.concatStringsSep "|" loggingContainerNames;
  in {
    assertions = [
      {
        assertion = (stackCommon.lokiUrl != null) || (stackCommon.prometheusUrl != null) || (stackCommon.openobserveUrl != null);
        message = "Alloy requires either loki, prometheus or openobserve url to be set.";
      }
    ];

    hmStacks.${stack}.settingsFile = mkDefault (
      import ./settings-config-journal.nix
      lib
      cfg
      stackCommon
      systemInfo
      loggingContainerRegex
      osConfig
    );

    virtualisation.quadlet.containers.${stack} = {
      inherit stackMetadata;

      unitConfig = {
        Wants = concatStringsSep " " (
          (optional config.hmStacks.docker-socket-proxy.enable "docker-socket-proxy.service")
          ++ (optional config.hmStacks.loki.enable "loki.service")
          ++ (optional config.hmStacks.prometheus.enable "prometheus.service")
          # alertmanager is in a POD, so we depend on the POD service
          ++ (optional config.hmStacks.alertmanager.enable "alertmanager-pod.service")
          ++ (optional config.hmStacks.openobserve.enable "openobserve.service")
        );
        After = concatStringsSep " " (
          (optional config.hmStacks.docker-socket-proxy.enable "docker-socket-proxy.service")
          ++ (optional config.hmStacks.loki.enable "loki.service")
          ++ (optional config.hmStacks.prometheus.enable "prometheus.service")
          # alertmanager is in a POD, so we depend on the POD service
          ++ (optional config.hmStacks.alertmanager.enable "alertmanager-pod.service")
          ++ (optional config.hmStacks.openobserve.enable "openobserve.service")
        );
      };

      stack-secrets = {
        "openobserve_token" = {source = cfg.openobserveToken;};
      };

      stack-files = [
        "${cfg.settingsFile}:${configDir}/config.alloy"
      ];

      containerConfig = {
        image = "docker.io/grafana/alloy:${cfg.imageVersion}";

        volumes = [
          "${configDir}:/etc/alloy:rw"
          "${dataDir}:/var/lib/alloy:rw"
          # Mount journal for reading Podman container logs
          "/var/log/journal:/var/log/journal:ro" # Persistent logs (Read-Only)
          "/run/systemd/journal:/run/systemd/journal:ro" # Runtime logs/socket (Read-Only)
          "/etc/machine-id:/etc/machine-id:ro" # Machine ID (Read-Only)
          # Socket mount is managed by mkSocketProxyOptionModule
        ];

        environments = {
          OTEL_RESOURCE_ATTRIBUTES = "host.name=${systemInfo.hostName}";
          JOURNAL_MAX_PRIORITY = "6";
        };

        exec = "run --server.http.listen-addr=0.0.0.0:${cfg.port} --storage.path=/var/lib/alloy/data --disable-reporting=true /etc/alloy/config.alloy";
      };

      traefik-ext = {
        enable = true;
        inherit (cfg) port;
        subdomain = "${stack}.${systemInfo.subdomain}";
      };

      homepage-ext = {
        enable = true;
      };

      gatus-ext = {
        enable = true;
        endpoint = "/-/ready";
        conditions = [
          "[STATUS] == 200"
          "[BODY] == Alloy is ready."
        ];
      };
    };
  });
}
