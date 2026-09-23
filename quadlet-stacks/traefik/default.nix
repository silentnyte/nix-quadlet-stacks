# Stack docs: <https://doc.traefik.io/traefik/>
{
  config,
  lib,
  pkgs,
  systemInfo,
  stackCommon,
  ...
}:
with lib; let
  stack = "traefik";
  stackMetadata = {
    displayName = "Traefik";
    group = "Networking";
    description = "Routes and load-balances HTTP networking traffic";
  };

  cfg = config.hmStacks.${stack};
  appCfg = config.virtualisation.quadlet.containers.${stack};
  dataDir = "${stackCommon.stacksDataDir}/${stack}";
  configDir = "${stackCommon.stacksConfigDir}/${stack}";

  subdomain = "${systemInfo.subdomain}.${cfg.domain}";
  url = "https://${stack}.${subdomain}";
  internalUrl = "http://${stack}:8082";

  yaml = pkgs.formats.yaml {};
in {
  imports = [
    (import ../docker-socket-proxy/mkSocketProxyOptionModule.nix {
      inherit stack;
      targetLocation = "/var/run/docker.sock";
    })
    ./remote-export.nix
    ./edge-ingress.nix
  ];
  options.hmStacks.${stack} = {
    enable = mkEnableOption stackMetadata.displayName;

    imageVersion = mkOption {
      type = types.str;
      default = "latest";
      description = "The specific container image tag/version to deploy.";
    };

    metricsPort = mkOption {
      type = types.str;
      default = "9100";
      description = ''
        The internal container port for metrics endpoint exposed to the reverse proxy or network.
        <https://doc.traefik.io/traefik/observability/metrics/prometheus/>
      '';
    };

    adminUser = mkOption {
      type = types.attrs;
      default = systemInfo.adminUser;
      description = "The administrative user record for notifications and SSL certificates.";
    };

    cfDnsApiToken = mkOption {
      type = types.path;
      example = config.sops.secrets."${stack}/cf_dns_api_token".path;
      description = "Path to the Cloudflare DNS API token secret file (CF_DNS_API_TOKEN_FILE).";
    };

    domain = mkOption {
      type = types.str;
      description = ''
        Base domain for Traefik.
        <https://doc.traefik.io/traefik/routing/entrypoints/>
      '';
      example = "example.com";
    };

    settingsTraefikFile = mkOption {
      inherit (yaml) type;
      apply = yaml.generate "traefik.yml";
      description = ''
        Structured configuration settings for ${stackMetadata.displayName}.
        These values are serialized to YAML and provided to the container.

        <https://doc.traefik.io/traefik/reference/static-configuration/cli/>
      '';
    };

    dynamicConfig = mkOption {
      inherit (yaml) type;
      description = ''
        Dynamic configuration (raw attrset; used for build-time validation and file generation).
        <https://doc.traefik.io/traefik/reference/install-configuration/providers/docker/>
      '';
    };

    extraDynamicConfig = mkOption {
      type = types.attrsOf types.anything;
      default = {};
      description = ''
        Extra dynamic configuration to merge cleanly with the default dynamicConfig.
        Useful for importing remote routes without wiping out natively defined middlewares.
      '';
    };

    settingsDynamicFile = mkOption {
      type = types.path;
      description = ''
        Generated dynamic configuration YAML file mounted into Traefik.
        Defaults to a file generated from `dynamicConfig`.
        Override with a raw file path to bypass Nix-based generation and validation.
        <https://doc.traefik.io/traefik/reference/routing-configuration/other-providers/file/>
      '';
      default = yaml.generate "dynamic.yml" (lib.recursiveUpdate cfg.dynamicConfig cfg.extraDynamicConfig);
    };

    grafanaDashboards = mkOption {
      type = types.listOf types.path;
      default = [
        ./grafana_access_log_dashboard.json
        ./grafana_metrics_dashboard.json
      ];
      description = "List of Grafana dashboard JSON files to provision for this stack.";
    };

    openobserveDashboards = mkOption {
      type = types.listOf types.path;
      default = [./o2_metrics_dashboard.json];
      description = "List of OpenObserve dashboard JSON files to provision for this stack.";
    };

    internalAllowedRanges = mkOption {
      type = types.listOf types.str;
      default = [
        # "127.0.0.1/32"
        # "192.0.2.1/16"   # Wireguard
        # "100.64.0.0/10"  # Tailscale
        "172.16.0.0/12"
        "192.168.0.0/16"
        # "fd7a:115c:a1e0::/48"  # Tailscale
      ];
      description = "List of IP ranges allowed by the internal whitelist middleware (private-chain).";
    };

    network = {
      name = lib.options.mkOption {
        type = lib.types.str;
        description = "Network name for Podman bridge network. Will be used by the Traefik proxy";
        default = "traefik-proxy";
      };
      subnet = mkOption {
        type = types.str;
        default = "10.42.1";
        description = "First 3 octets of the subnet for the podman traefik proxy network (e.g. '10.42.1').";
      };
    };
  };

  config = mkIf cfg.enable {
    assertions = [
      {
        assertion = !config.hmStacks.crowdsec.traefikBouncer.enable || config.hmStacks.crowdsec.enable;
        message = "The option 'config.hmStacks.crowdsec.traefikBouncer.enable' is set to true, but the 'crowdsec' stack is not enabled.";
      }
    ];

    # Set the static configuration with conditional merging
    hmStacks.${stack} = {
      settingsTraefikFile = mkMerge [
        (import ./settings-traefik.nix lib cfg)

        # TODO(traefik): review socket activation and assigning a fixed docker ip https://github.com/eriksjolund/podman-traefik-socket-activation
        (mkIf cfg.useSocketProxy {
          providers.docker.endpoint = cfg.socketHost;
        })

        (mkIf appCfg.alloy-ext.metricsEnabled {
          entryPoints.metrics.address = ":${cfg.metricsPort}";
          metrics.prometheus = {
            entryPoint = "metrics";
          };
        })
      ];

      # Set the dynamic configuration with a default
      dynamicConfig = mkDefault (import ./settings-dynamic.nix {
        inherit lib cfg;
        inherit (config) hmStacks;
      });
    };

    hmStacks.crowdsec.acquis = mkIf config.hmStacks.crowdsec.acquis.enable {
      settingsAcquisFile.traefik = {
        source = "docker";
        container_name = [stack];
        labels = {
          type = "traefik";
        };
      };

      collections = ["crowdsecurity/traefik"];
    };

    virtualisation.quadlet.containers.${stack} = {
      inherit stackMetadata;

      unitConfig = {
        Wants = [
          "podman-user-wait-network-online.service"
          "wait-for-dns.service"
        ];
        After = [
          "podman-user-wait-network-online.service"
          "wait-for-dns.service"
        ];
      };

      stack-secrets = {
        "cf_dns_api_token" = {
          source = cfg.cfDnsApiToken;
        };
      };

      stack-files = [
        "${cfg.settingsTraefikFile}:${configDir}/traefik.yml"
        "${cfg.settingsDynamicFile}:${configDir}/conf.d/00-default.yml"
      ];

      containerConfig = {
        image = "docker.io/library/traefik:${cfg.imageVersion}";
        # userns = "keep-id";
        # user = "1000:100";

        # When not in the pangolin pod (pangolin disabled), keep the normal network.
        # TODO(pangolin): Can pangolin use docker-socket-proxy
        networks =
          mkIf (!(config.hmStacks.pangolin.enable or false))
          (["${cfg.network.name}:ip=${cfg.network.subnet}.11"] ++ (optional cfg.useSocketProxy "docker-socket-proxy"));

        volumes = [
          # Socket mount is managed by mkSocketProxyOptionModule
          "${configDir}:/etc/traefik:rw"
          "${dataDir}:/letsencrypt:rw"
          "${dataDir}/plugins-storage:/plugins-storage:rw"
        ];

        environments = {
          CF_DNS_API_TOKEN_FILE = "/run/secrets/cf_dns_api_token";
        };

        labels = {
          "traefik.enable" = "true";

          # External dashboard (with private middleware for security)
          "traefik.http.routers.dashboard.rule" = "Host(`${stack}.${subdomain}`)";
          "traefik.http.routers.dashboard.service" = "api@internal";
          "traefik.http.routers.dashboard.entrypoints" = "websecure";
          "traefik.http.routers.dashboard.middlewares" = "private-chain@file";
          "traefik.http.routers.dashboard.tls" = "true";
          "traefik.http.routers.dashboard.tls.certresolver" = "letsencrypt";
          "traefik.http.routers.dashboard.tls.domains[0].main" = "${cfg.domain}";
          "traefik.http.routers.dashboard.tls.domains[0].sans" = "*.${cfg.domain}, *.${subdomain}";

          # Internal dashboard (no middleware, for container-to-container access)
          "traefik.http.routers.dashboard-internal.rule" = "Host(`${stack}`)";
          "traefik.http.routers.dashboard-internal.service" = "api@internal";
          "traefik.http.routers.dashboard-internal.entrypoints" = "api-internal";
        };
      };

      # Socket activation for ports 80 and 443
      stack-sockets = [
        {
          port = 80;
          fileDescriptorName = "web";
        }
        {
          port = 443;
          fileDescriptorName = "websecure";
        }
      ];

      alloy-ext = {
        inherit (cfg) metricsPort;
      };

      # Homepage docker labels integration via extension
      homepage-ext = {
        enable = true;
        href = url;
        widget = mkDefault {
          type = "traefik";
          url = internalUrl;
        };
      };

      gatus-ext = {
        enable = true;
        baseUrl = internalUrl;
        endpoint = "/api/overview";
        conditions = [
          "[STATUS] == 200"
          "[BODY].http.routers.errors == 0"
          "[BODY].http.routers.warnings == 0"
          "[BODY].http.services.errors == 0"
          # "[BODY].providers == contains(Docker)"
        ];
      };
    };

    virtualisation.quadlet.networks.${cfg.network.name} = {
      networkConfig = {
        driver = "bridge";
        subnets = ["${cfg.network.subnet}.0/24"];
        gateways = ["${cfg.network.subnet}.1"];
        ipRanges = ["${cfg.network.subnet}.128/25"];
      };
    };
  };
}
