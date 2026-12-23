# Stack docs: <https://doc.traefik.io/traefik/>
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
  stack = "traefik";
  stackMeta = {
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

  yaml = pkgs.formats.yaml {};
in {
  imports = [
    ./remote-export.nix
    ./edge-ingress.nix
    ./service-log-rotate.nix
  ];
  options.hmStacks.${stack} = {
    enable = mkEnableOption stackMeta.displayName;

    # renovate: datasource=docker depName=docker.io/traefik
    imageVersion = mkOption {
      type = types.str;
      default = "v3.7.17";
      description = "The specific container image tag/version to deploy.";
    };

    adminUser = mkOption {
      type = types.attrs;
      default = systemInfo.adminUser;
      description = "The administrative user record for notifications and SSL certificates.";
    };

    acmeChallenge = mkOption {
      type = types.enum [
        "dns"
        "http"
        "tls"
      ];
      default = "dns";
      description = ''
        ACME challenge type for Let's Encrypt certificates:
        - "dns": Wildcard DNS-01 challenge via Cloudflare (`cfDnsApiToken` required).
        - "http": Per-host HTTP-01 challenge on the `web` entrypoint (:80).
        - "tls": Per-host TLS-ALPN-01 challenge on the `websecure` entrypoint (:443).
      '';
    };

    cfDnsApiToken = mkOption {
      type = types.nullOr types.path;
      default = null;
      example = config.sops.secrets."${stack}/cf_dns_api_token".path;
      description = "Path to the Cloudflare DNS API token secret file (CF_DNS_API_TOKEN_FILE). Required when `acmeChallenge = \"dns\"`.";
    };

    domain = mkOption {
      type = types.str;
      default = systemInfo.domain;
      description = ''
        Base domain for Traefik.
        <https://doc.traefik.io/traefik/routing/entrypoints/>
      '';
      example = "example.com";
    };

    provider = mkOption {
      type = types.enum [
        "docker"
        "file"
      ];
      default = "file";
      description = ''
        How services are registered in Traefik.
        "file" (recommended): routes and services are generated directly into the dynamic config file.
          This disables the Docker provider and Podman socket exposure.
        "docker": routes are created via container labels (Docker provider via socket-proxy).
      '';
    };

    settings = mkSettingsOption {
      format = yaml;
      fileName = "traefik.yml";
      description = ''
        Structured static configuration settings for ${stackMeta.displayName}.
        Serialized to YAML and mounted via `stack-files`. Override with a custom path to supply an external file.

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
      visible = false;
      description = ''
        Generated dynamic configuration YAML file mounted into Traefik.
        Defaults to a file generated from `dynamicConfig`.
        Override with a raw file path to bypass Nix-based generation and validation.
        <https://doc.traefik.io/traefik/reference/routing-configuration/other-providers/file/>
      '';
      default = yaml.generate "dynamic.yml" (
        lib.recursiveUpdate
        cfg.dynamicConfig
        (lib.recursiveUpdate (
            if cfg.provider == "file"
            then cfg.dynamicConfigExport
            else {}
          )
          cfg.extraDynamicConfig)
      );
    };

    grafanaDashboards = mkOption {
      type = types.listOf types.path;
      default = [
        ./grafana_logs_dashboard.json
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
      default = [];
      description = "List of IP ranges allowed by the internal whitelist middleware (`private-chain`). Appends to the module's loopback and internal LAN base CIDRs; use `lib.mkForce` to replace them.";
    };

    trustedProxies = mkOption {
      type = types.nullOr (types.listOf types.str);
      default = systemInfo.trustedProxies or null;
      example = ["192.0.2.10/32"];
      description = ''
        List of trusted reverse proxy CIDRs for `X-Forwarded-*` headers on `web` (:80)
        and `websecure` (:443) (e.g., LAN peer Traefik nodes calling local Authelia
        ForwardAuth). Inbound mTLS edge ingress (`websecure-edge` :8443) derives its
        trusted proxy separately from `proxyValidation.edgeIP`.

        Security trade-off: trusting a proxy lets downstream apps (e.g., Authelia
        ForwardAuth/regulation and CrowdSec) observe real client IPs and hosts, while
        `ipAllowList` (`private-chain`) and `ClientIP()` still match the TCP peer address.
        However, a compromised trusted proxy can forge `X-Forwarded-*` headers.
      '';
    };

    network = {
      name = lib.options.mkOption {
        type = lib.types.str;
        description = "Network name for Podman bridge network. Will be used by the Traefik proxy";
        default = "traefik-proxy";
      };
      subnet = mkOption {
        type = types.str;
        default = systemInfo.containerSubnet;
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
      {
        assertion = cfg.acmeChallenge != "dns" || cfg.cfDnsApiToken != null;
        message = "hmStacks.traefik: `cfDnsApiToken` must be set when `acmeChallenge = \"dns\"`.";
      }
    ];

    # Set the static configuration with conditional merging
    hmStacks.${stack} = {
      # Base loopback + internal LAN CIDRs in config (not option default) so host entries append; use mkForce to replace
      internalAllowedRanges = [
        "127.0.0.1/32"
        "::1/128"
        "${systemInfo.ipv4Prefix}.10.0/24" # Internal LAN
        "${systemInfo.ulaPrefix}:10::/64" # Internal LAN ULA IPv6
        # Disabled: WireGuard subnet unused; append per-host if enabled
        # "${systemInfo.wgSubnet}.0/24" # Wireguard
        # "${systemInfo.ulaPrefix}:100::/64" # Wireguard ULA IPv6
        #
        # Disabled: prevents compromised internet-facing containers on traefik-proxy from reaching unauthenticated private-chain endpoints (loki/prometheus)
        # "172.16.0.0/12" # Local container bridge fallback
        # "${systemInfo.containerSubnet}.0/24" # Local container subnet
        #
        # Disabled: broad CGNAT/ULA includes untrusted edge vps and edge-guests; pin individual admin /32s per host instead
        # "100.64.0.0/10" # Tailscale
        # "fd7a:115c:a1e0::/48" # Tailscale
      ];

      settings = mkMerge [
        (import ./settings-traefik.nix {inherit lib cfg subdomain;})

        # TODO(traefik): review socket activation and assigning a fixed docker ip https://github.com/eriksjolund/podman-traefik-socket-activation
        (mkIf (cfg.provider == "docker" && appCfg.socket-proxy-ext.enable) {
          providers.docker.endpoint = appCfg.socket-proxy-ext.socketHost;
        })

        (mkIf appCfg.alloy-ext.metricsEnabled {
          entryPoints.metrics = {
            address = ":${appCfg.meta.metricsPort}";
            http.aliasHeadersStrategy = "delete";
          };
          metrics.prometheus = {
            entryPoint = "metrics";
            addRoutersLabels = true;
          };
        })
      ];

      # Set the dynamic configuration with a default
      dynamicConfig = mkDefault (import ./settings-dynamic.nix {
        inherit lib cfg stack subdomain;
        inherit (config) hmStacks;
      });
    };

    hmStacks.crowdsec.acquis = mkIf config.hmStacks.crowdsec.acquis.enable {
      sources.traefik = {
        source = "file";
        filenames = ["/var/log/traefik/access.log"];
        labels = {
          type = "traefik";
        };
      };

      collections = ["crowdsecurity/traefik"];
    };

    virtualisation.quadlet.containers.crowdsec = mkIf ((config.hmStacks.crowdsec.enable or false) && (config.hmStacks.crowdsec.acquis.enable or false)) {
      containerConfig.volumes = [
        "${dataDir}/logs:/var/log/traefik:ro"
      ];
    };

    virtualisation.quadlet.containers.${stack} = {
      meta =
        stackMeta
        // {
          alertTier = mkDefault 5;
          ip = mkIf (!(config.hmStacks.pangolin.enable or false)) (mkDefault "${cfg.network.subnet}.11");
          port = mkDefault "8082";
          socketProxy = mkDefault (cfg.provider == "docker");
          subdomain = mkDefault "${stack}.${systemInfo.subdomain}";
          metricsPort = mkDefault "9100";
          healthPath = mkDefault "/api/overview";
          healthConditions = mkDefault [
            "[STATUS] == 200"
            "[BODY].http.routers.errors == 0"
            "[BODY].http.routers.warnings == 0"
            "[BODY].http.services.errors == 0"
          ];
        };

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

      socket-proxy-ext.permissions = mkIf (cfg.provider == "docker") {
        GET = with config.hmStacks.socket-proxy.sections; [
          containers
          networks
          events
          info
        ];
      };

      stack-secrets = mkIf (cfg.acmeChallenge == "dns" && cfg.cfDnsApiToken != null) {
        "cf_dns_api_token" = {
          source = cfg.cfDnsApiToken;
        };
      };

      stack-files = [
        "${cfg.settings}:${configDir}/traefik.yml"
        "${cfg.settingsDynamicFile}:${configDir}/conf.d/00-default.yml"
      ];

      containerConfig = {
        image = "docker.io/traefik:${cfg.imageVersion}";

        healthCmd = "traefik healthcheck --ping";

        volumes = [
          # Socket mount is managed by socket-proxy-ext
          "${configDir}:/etc/traefik:rw"
          "${dataDir}:/letsencrypt:rw"
          "${dataDir}/plugins-storage:/plugins-storage:rw"
          "${dataDir}/logs:/var/log/traefik:rw"
        ];

        environments = mkIf (cfg.acmeChallenge == "dns") {
          CF_DNS_API_TOKEN_FILE = "/run/secrets/cf_dns_api_token";
          CLOUDFLARE_PROPAGATION_TIMEOUT = "300";
          CLOUDFLARE_POLLING_INTERVAL = "10";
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

      # Traefik dashboard uses the internal 'api@internal' handler defined in container labels
      # rather than standard reverse-proxy loadbalancer labels generated by traefik-ext.
      traefik-ext.enable = false;

      # Homepage docker labels integration via extension
      homepage-ext = {
        href = url;
        widget = mkDefault {
          type = "traefik";
          url = appCfg.meta.internalUrl;
        };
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
