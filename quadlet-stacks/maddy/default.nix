# Stack docs: <https://maddy.email/docker/>
{
  config,
  lib,
  systemInfo,
  stackCommon,
  ...
}:
with lib; let
  stack = "maddy";
  stackMetadata = {
    displayName = "Maddy";
    group = "Communication";
    description = "Composable all-in-one mail server";
  };

  cfg = config.hmStacks.${stack};
  dataDir = "${stackCommon.stacksDataDir}/${stack}";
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
      default = "9749";
      description = "The internal metrics or proxy port exposed to the network.";
    };

    primaryDomain = mkOption {
      type = types.str;
      default = systemInfo.domain;
      description = "Primary email domain for Maddy (MADDY_DOMAIN).";
    };

    hostname = mkOption {
      type = types.str;
      default = "mx.${systemInfo.domain}";
      description = "Mail server hostname for Maddy (MADDY_HOSTNAME).";
    };

    publishPorts = mkOption {
      type = types.listOf types.str;
      default = [
        "25:25"
        "143:143"
        "465:465"
        "587:587"
        "993:993"
      ];
      description = "Port mappings to publish for Maddy mail services (SMTP, IMAP, SMTPS, IMAPS).";
    };

    tlsCert = mkOption {
      type = types.nullOr types.path;
      default = null;
      example = config.sops.secrets."${stack}/tls_cert".path;
      description = "Path to fullchain TLS certificate file to mount into /data/tls/fullchain.pem.";
    };

    tlsKey = mkOption {
      type = types.nullOr types.path;
      default = null;
      example = config.sops.secrets."${stack}/tls_key".path;
      description = "Path to TLS private key file to mount into /data/tls/privkey.pem.";
    };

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
      inherit stackMetadata;

      stack-secrets = mkMerge [
        (mkIf (cfg.tlsCert != null) {
          "tls_fullchain" = {
            source = cfg.tlsCert;
            target = "/data/tls/fullchain.pem";
          };
        })
        (mkIf (cfg.tlsKey != null) {
          "tls_privkey" = {
            source = cfg.tlsKey;
            target = "/data/tls/privkey.pem";
          };
        })
      ];

      containerConfig = {
        image = "docker.io/foxcpp/maddy:${cfg.imageVersion}";

        inherit (cfg) publishPorts;

        volumes = [
          "${dataDir}:/data:rw"
        ];

        environments = {
          MADDY_HOSTNAME = cfg.hostname;
          MADDY_DOMAIN = cfg.primaryDomain;
        };
      };

      traefik-ext = {
        enable = true;
        inherit (cfg) port;
        subdomain = "mx";
      };

      homepage-ext = {
        enable = true;
      };

      gatus-ext = {
        enable = true;
        endpoint = "/";
        conditions = [
          "[STATUS] == 200"
        ];
      };
    };
  };
}
