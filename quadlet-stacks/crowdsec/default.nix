# Stack docs: <https://docs.crowdsec.net/>
#
# ### Client Registration
# ```bash
# podman exec crowdsec cscli lapi register -u https://crowdsec.example.com
# ```
#
# ### Server Validation
# ```bash
# podman exec crowdsec cscli machines list
# podman exec crowdsec cscli machines validate <MACHINE_NAME>
# ```
{
  config,
  lib,
  pkgs,
  stackCommon,
  mkSettingsOption,
  ...
}:
with lib; let
  stack = "crowdsec";
  stackMeta = {
    displayName = "CrowdSec";
    group = "Security";
    description = "Provides collaborative threat prevention and IP blocking";
  };

  cfg = config.hmStacks.${stack};
  appCfg = config.virtualisation.quadlet.containers.${stack};
  dataDir = "${stackCommon.stacksDataDir}/${stack}";
  configDir = "${stackCommon.stacksConfigDir}/${stack}";

  yaml = pkgs.formats.yaml {};

  # renovate: datasource=docker depName=docker.io/crowdsecurity/crowdsec
  imageVersion = "v1.8.3";

  # firewallBouncer requires the Debian image variant to read host systemd journal logs
  imageTag =
    if cfg.firewallBouncer.enable && !(hasSuffix "-debian" imageVersion)
    then "${imageVersion}-debian"
    else imageVersion;

  whitelistParserFile = yaml.generate "00-whitelist-admin.yaml" {
    name = "custom/whitelist-admin";
    description = "Whitelist admin and tailnet IPs";
    whitelist = {
      reason = "Admin and tailnet IPs";
      cidr = cfg.whitelistCIDRs;
    };
  };

  provisionMachines = optionalAttrs (cfg.dashboardReader.enable && !cfg.remoteAgent.enable) {
    ${cfg.dashboardReader.username} = "/run/secrets/dashboard_reader_password";
  };

  provisionMachinesScript = pkgs.callPackage ./provision-machines.nix {
    inherit stack;
    machines = provisionMachines;
  };
in {
  imports = [
    ./remote-agent.nix
    ./service-upgrade.nix
  ];

  options.hmStacks.${stack} = {
    enable = mkEnableOption stackMeta.displayName;

    lapiHost = mkOption {
      type = types.str;
      default = "${stack}:${appCfg.meta.port}";
      description = "Host of the CrowdSec LAPI server.";
    };

    lapiScheme = mkOption {
      type = types.enum ["http" "https"];
      default =
        if cfg.remoteAgent.enable
        then "https"
        else "http";
      defaultText = literalExpression ''if config.hmStacks.crowdsec.remoteAgent.enable then "https" else "http"'';
      description = "Scheme of the CrowdSec LAPI server (`https` by default for remote agents, `http` for local container-to-container LAPI).";
    };

    whitelistCIDRs = mkOption {
      type = types.listOf types.str;
      default =
        [
          "127.0.0.1/32"
          "::1/128"
          "100.64.0.0/10"
          "fd7a:115c:a1e0::/48"
        ]
        ++ stackCommon.trustedSiteCIDRs;
      defaultText = literalExpression ''[ "127.0.0.1/32" "::1/128" "100.64.0.0/10" "fd7a:115c:a1e0::/48" ] ++ config.hmStacks.common.trustedSiteCIDRs'';
      description = "List of CIDRs to whitelist in CrowdSec parser.";
    };

    agentUsername = mkOption {
      type = types.str;
      default = "remote_agent";
      description = "Username for the CrowdSec remote agent LAPI account.";
    };

    agentPassword = mkOption {
      type = types.path;
      example = literalExpression ''config.sops.secrets."${stack}/remote_agent_password".path'';
      description = "Path to the sops-managed password file for the CrowdSec remote agent LAPI account.";
    };

    dashboardReader = {
      enable = mkOption {
        type = types.bool;
        default = !cfg.remoteAgent.enable && (config.hmStacks.homepage.enable or false);
        defaultText = literalExpression "!config.hmStacks.crowdsec.remoteAgent.enable && config.hmStacks.homepage.enable";
        description = "Provision a dedicated CrowdSec LAPI machine account for dashboard widgets (e.g., Homepage) and wire it into Homepage.";
      };

      username = mkOption {
        type = types.str;
        default = "dashboard_reader";
        description = "CrowdSec LAPI machine username for dashboard widgets.";
      };

      password = mkOption {
        type = types.nullOr types.path;
        default = null;
        example = literalExpression ''config.sops.secrets."${stack}/dashboard_reader_password".path'';
        description = "Path to the sops-managed password file for the dashboard reader LAPI account.";
      };
    };

    settings = mkSettingsOption {
      format = yaml;
      fileName = "config.yaml.local";
      description = ''
        Structured configuration settings for ${stackMeta.displayName}.
        Serialized to YAML and mounted via `stack-files`. Override with a custom path to supply an external file.

        <https://docs.crowdsec.net/docs/configuration/crowdsec_configuration/>
      '';
    };

    grafanaDashboards = mkOption {
      type = types.listOf types.path;
      default = [
        ./grafana_metrics_dashboard.json
      ];
      description = "List of Grafana dashboard JSON files to provision for this stack.";
    };

    openobserveDashboards = mkOption {
      type = types.listOf types.path;
      default = optional (builtins.pathExists ./o2_dashboard.json) ./o2_dashboard.json;
      description = "List of OpenObserve dashboard JSON files to provision for this stack.";
    };

    traefikBouncer = {
      enable = mkOption {
        type = types.bool;
        default = cfg.enable && config.hmStacks.traefik.enable;
        defaultText = literalExpression "config.hmStacks.crowdsec.enable && config.hmStacks.traefik.enable";
        description = ''
          Enable CrowdSec bouncer for Traefik.
          This adds the CrowdSec bouncer plugin to Traefik and automatically adds it to the public middleware.
          Requires traefik to be enabled.
        '';
      };

      # renovate: datasource=github-releases depName=maxlerebourg/crowdsec-bouncer-traefik-plugin
      pluginVersion = mkOption {
        type = types.str;
        default = "v1.8.5";
        description = "The specific Traefik bouncer plugin version to deploy.";
      };

      key = mkOption {
        type = types.path;
        example = literalExpression ''config.sops.secrets."${stack}/bouncer_traefik_key".path'';
        description = "Bouncer key for Traefik plugin.";
      };

      clientTrustedIPs = mkOption {
        type = types.listOf types.str;
        default =
          [
            "127.0.0.1/32"
            "::1/128"
            "172.16.0.0/12"
            # Omit Tailscale ranges by default so Tailscale-proxied edge traffic cannot bypass the bouncer;
            # Tailscale peers are whitelisted in CrowdSec parsers via whitelistCIDRs (add per-host on edge nodes if needed).
            # "100.64.0.0/10" # Tailscale
            # "fd7a:115c:a1e0::/48" # Tailscale
          ]
          ++ stackCommon.trustedSiteCIDRs;
        defaultText = literalExpression ''[ "127.0.0.1/32" "::1/128" "172.16.0.0/12" ] ++ config.hmStacks.common.trustedSiteCIDRs'';
        description = "List of trusted IPs for Traefik bouncer.";
      };

      forwardedHeadersTrustedIPs = mkOption {
        type = types.listOf types.str;
        default = unique (
          (optionals ((config.hmStacks.traefik.trustedProxies or null) != null) config.hmStacks.traefik.trustedProxies)
          ++ (optional ((config.hmStacks.traefik.proxyValidation.enable or false) && (config.hmStacks.traefik.proxyValidation.edgeIP or null) != null) "${config.hmStacks.traefik.proxyValidation.edgeIP}/32")
        );
        description = "List of upstream proxy CIDRs trusted to supply X-Forwarded-For headers to the CrowdSec bouncer. Defaults to hmStacks.traefik.trustedProxies plus hmStacks.traefik.proxyValidation.edgeIP when enabled.";
      };
    };

    firewallBouncer = {
      enable = mkOption {
        type = types.bool;
        default = false;
        description = ''
          Enable CrowdSec bouncer for host firewall (nftables).
          This auto-registers the bouncer key in CrowdSec and publishes LAPI on 127.0.0.1 for the host service.
        '';
      };

      key = mkOption {
        type = types.path;
        example = literalExpression ''config.sops.secrets."${stack}/bouncer_firewall_key".path'';
        description = "Bouncer key for host firewall bouncer.";
      };

      filters = mkOption {
        type = types.listOf types.str;
        default = ["_SYSTEMD_UNIT=sshd.service"];
        description = "Systemd journal filters for log acquisition.";
      };
    };

    acquis = {
      enable = mkOption {
        type = types.bool;
        default = false;
        description = ''
          Enable CrowdSec acquis log collection.
        '';
      };

      sources = mkOption {
        type = types.attrsOf (
          types.submodule {
            freeformType = yaml.type;
            options = {
              source = mkOption {
                type = types.str;
                description = "Which type of datasource to use";
                example = "docker";
              };
              log_level = mkOption {
                type = types.str;
                default = "info";
                description = "Log level to use in the datasource";
              };
              labels = mkOption {
                type = types.submodule {
                  freeformType = yaml.type;
                  options = {
                    type = mkOption {
                      type = types.str;
                    };
                  };
                };
                default = {};
                description = ''
                  A map of labels to add to the event. The type label is mandatory, and used by the Security Engine to choose which parser to use.

                  <https://docs.crowdsec.net/docs/next/log_processor/data_sources/intro#labels>
                '';
              };
            };
          }
        );
        default = {};
        description = ''
          Acquisitions settings for CrowdSec.
          Each attribute set value will be mapped to an acquis configuration.

          <https://docs.crowdsec.net/docs/next/log_processor/data_sources/intro>
        '';
        apply = settings:
          settings
          |> mapAttrs (
            _: settings:
              settings
              // optionalAttrs (settings.source == "docker" && appCfg.socket-proxy-ext.enable) {
                docker_host = appCfg.socket-proxy-ext.socketHost;
              }
          )
          |> mapAttrs (acquisName: settings: yaml.generate "${acquisName}-acquis.yaml" settings);
      };

      collections = mkOption {
        type = types.listOf types.str;
        default = [];
        example = ["LePresidente/adguardhome" "crowdsecurity/aws-console"];
        description = ''
          Collections to install. These will be joined by spaces and passed
          as the `COLLECTIONS` environment variable.

          <https://app.crowdsec.net/hub/collections>
        '';
      };
    };
  };

  config = mkIf cfg.enable {
    assertions = [
      {
        assertion = !cfg.traefikBouncer.enable || config.hmStacks.traefik.enable;
        message = "The option 'hmStacks.crowdsec.traefikBouncer.enable' is set to true, but 'hmStacks.traefik.enable' is false.";
      }
      {
        assertion = !(cfg.dashboardReader.enable && cfg.remoteAgent.enable);
        message = "hmStacks.crowdsec.dashboardReader cannot be enabled when hmStacks.crowdsec.remoteAgent.enable is true.";
      }
      {
        assertion = !cfg.dashboardReader.enable || cfg.dashboardReader.password != null;
        message = "hmStacks.crowdsec.dashboardReader.password must be set when hmStacks.crowdsec.dashboardReader.enable is true.";
      }
    ];

    hmStacks.${stack} = {
      settings = mkDefault {
        common = {
          log_level = "warn";
        };
        db_config = {
          use_wal = true;
        };
        crowdsec_service = {
          acquisition_path = "/dev/null";
        };
        prometheus = {
          enabled = appCfg.alloy-ext.metricsEnabled;
          level = "full";
          listen_addr = "0.0.0.0";
          listen_port = toInt appCfg.meta.metricsPort;
        };
      };
      acquis = {
        collections =
          ["crowdsecurity/http-cve" "crowdsecurity/whitelist-good-actors"]
          ++ optional cfg.firewallBouncer.enable "crowdsecurity/sshd"
          ++ optional cfg.firewallBouncer.enable "crowdsecurity/linux";
        sources = mkIf cfg.firewallBouncer.enable {
          journal = {
            source = "journalctl";
            journalctl_filter = cfg.firewallBouncer.filters;
            labels = {
              type = "syslog";
            };
          };
        };
      };
    };

    # Configure Traefik dynamic config
    hmStacks.traefik = mkIf cfg.traefikBouncer.enable {
      dynamicConfig = mkDefault {
        http.middlewares.crowdsec-bouncer.plugin.crowdsec-bouncer =
          {
            enabled = true;
            logLevel = "INFO";
            updateIntervalSeconds = 60;
            updateMaxFailure = 0;
            defaultDecisionSeconds = 60;
            httpTimeoutSeconds = 10;
            crowdsecMode = "stream"; # In live mode every uncached request calls CrowdSec LAPI container
            crowdsecAppsecEnabled = false;
            crowdsecAppsecHost = "${stack}:7422";
            crowdsecAppsecPath = "/";
            crowdsecAppsecFailureBlock = true;
            crowdsecAppsecUnreachableBlock = true;
            crowdsecAppsecBodyLimit = 10485760;
            crowdsecLapiKeyFile = "/run/secrets/bouncer_key_traefik";
            crowdsecLapiScheme = cfg.lapiScheme;
            crowdsecLapiHost = cfg.lapiHost;
            crowdsecLapiPath = "/";
            crowdsecLapiTLSInsecureVerify = false;
            clientTrustedIPs = cfg.traefikBouncer.clientTrustedIPs;
          }
          // optionalAttrs (cfg.traefikBouncer.forwardedHeadersTrustedIPs != []) {
            forwardedHeadersTrustedIPs = cfg.traefikBouncer.forwardedHeadersTrustedIPs;
          };
        http.middlewares.public-chain.chain.middlewares = mkOrder 10 ["crowdsec-bouncer"];
        http.middlewares.private-chain.chain.middlewares = mkOrder 10 ["crowdsec-bouncer"];
      };

      # Add bouncer plugin to Traefik static config
      settings = {
        experimental.plugins.crowdsec-bouncer = {
          moduleName = "github.com/maxlerebourg/crowdsec-bouncer-traefik-plugin";
          version = cfg.traefikBouncer.pluginVersion;
        };
      };
    };

    # Pass bouncer key to Traefik container and configure startup order
    virtualisation.quadlet.containers.traefik = mkIf cfg.traefikBouncer.enable {
      stack-secrets = {
        "bouncer_key_traefik" = {source = cfg.traefikBouncer.key;};
      };
      unitConfig = {
        Wants = ["wait-for-crowdsec.service"];
        After = ["wait-for-crowdsec.service"];
      };
    };

    # Pass dedicated dashboard reader credentials to Homepage container (LAPI hosts only)
    virtualisation.quadlet.containers.homepage = mkIf (cfg.dashboardReader.enable && (config.hmStacks.homepage.enable or false)) {
      stack-secrets = {
        "crowdsec_dashboard_reader_password" = {source = cfg.dashboardReader.password;};
      };

      containerConfig.environments = {
        HOMEPAGE_FILE_CROWDSEC_PASSWORD = "/run/secrets/crowdsec_dashboard_reader_password";
      };
    };

    virtualisation.quadlet.containers.${stack} = {
      # backup-ext not needed: ephemeral decision/ban cache re-fetched from CAPI (db at ${dataDir}/crowdsec.db)

      meta =
        stackMeta
        // {
          alertTier = mkDefault 5;
          ip = mkDefault "${config.hmStacks.traefik.network.subnet}.12";
          port = mkDefault "8080";
          socketProxy = mkDefault true;
          subdomain = mkDefault "${stack}.${stackCommon.subdomain}";
          metricsPort = mkDefault "6060";
          healthPath = mkDefault (
            if cfg.remoteAgent.enable
            then ""
            else "/health"
          );
          healthConditions = mkDefault (
            if cfg.remoteAgent.enable
            then ""
            else [
              "[STATUS] == 200"
              "[BODY].status == up"
            ]
          );
        };

      socket-proxy-ext.permissions = {
        GET = with config.hmStacks.socket-proxy.sections; [
          containers
          info
          events
        ];
      };

      serviceConfig = mkIf (provisionMachines != {}) {
        ExecStartPost = [
          "-${getExe provisionMachinesScript}"
        ];
      };

      stack-secrets =
        {
          "remote_agent_password" = {
            source = cfg.agentPassword;
            type = "env";
            target = "AGENT_PASSWORD";
          };
        }
        // optionalAttrs (cfg.dashboardReader.enable && !cfg.remoteAgent.enable) {
          "dashboard_reader_password" = {source = cfg.dashboardReader.password;};
        }
        // optionalAttrs (cfg.traefikBouncer.enable && !cfg.remoteAgent.enable) {
          # In-container name must keep the `bouncer_key_` prefix expected by upstream docker_start.sh
          "bouncer_key_traefik" = {source = cfg.traefikBouncer.key;};
        }
        // optionalAttrs (cfg.firewallBouncer.enable && !cfg.remoteAgent.enable) {
          "bouncer_key_firewall" = {source = cfg.firewallBouncer.key;};
        };

      stack-files =
        [
          "${cfg.settings}:${configDir}/config.yaml.local"
        ]
        ++ optional (cfg.whitelistCIDRs != []) "${whitelistParserFile}:${configDir}/parsers/s02-enrich/00-whitelist-admin.yaml"
        ++ (mapAttrsToList (acquisName: file: "${file}:${configDir}/acquis.d/${acquisName}.yaml") cfg.acquis.sources);

      containerConfig = {
        image = mkDefault "docker.io/crowdsecurity/crowdsec:${imageTag}";

        publishPorts = optional cfg.firewallBouncer.enable "127.0.0.1:${appCfg.meta.port}:${appCfg.meta.port}";

        # cscli lapi status generates increased log spam
        healthCmd =
          if cfg.remoteAgent.enable
          then "wget -q -O /dev/null -T 3 -t 1 -Y off -nv http://127.0.0.1:${appCfg.meta.metricsPort}/metrics"
          # debian image does not include wget
          # else "wget -q -O /dev/null -T 3 -t 1 -Y off -nv http://127.0.0.1:${appCfg.meta.port}${appCfg.meta.healthPath}";
          else "cscli lapi status";
        healthStartupRetries = 20;

        volumes =
          [
            "${dataDir}:/var/lib/crowdsec/data:rw"
            "${configDir}:/etc/crowdsec:rw"
          ]
          ++ optionals cfg.firewallBouncer.enable [
            "/var/log/journal:/var/log/journal:ro"
            "/etc/machine-id:/etc/machine-id:ro"
          ];

        # Preserve host vops's supplementary systemd-journal group to read 0640 /var/log/journal
        addGroups = optional cfg.firewallBouncer.enable "keep-groups";

        environments =
          {
            AGENT_USERNAME = cfg.agentUsername;
            COLLECTIONS = builtins.concatStringsSep " " cfg.acquis.collections;
            LOCAL_API_URL = mkDefault "http://0.0.0.0:8080/"; # Will be correctly overridden by remote-agent module if enabled
            # Suppress Gin debug/startup output on LAPI stdout
            GIN_MODE = "release";
            # CAPI_WHITELISTS_PATH = ; # TODO(crowdsec): add whitelist for remote agents
          }
          // optionalAttrs (cfg.traefikBouncer.enable && !cfg.remoteAgent.enable) {
            BOUNCER_KEY_TRAEFIK_FILE = "/run/secrets/bouncer_key_traefik";
          }
          // optionalAttrs (cfg.firewallBouncer.enable && !cfg.remoteAgent.enable) {
            BOUNCER_KEY_FIREWALL_FILE = "/run/secrets/bouncer_key_firewall";
          };
      };

      traefik-ext = {
        useBaseMiddleware = false;
        extraMiddleware = ["ipwhitelist-internal" "security-headers"];
      };

      homepage-ext = {
        hideVisitURL = stackCommon.grafanaUrl == null;
        href =
          if stackCommon.grafanaUrl != null
          then "${stackCommon.grafanaUrl}/d/metrics-crowdsec"
          else "";
        # FIXME(crowdsec): homepage api shows `cscli alerts list -a` it should not use `-a`
        widget = mkDefault (
          if !cfg.dashboardReader.enable
          then null
          else {
            type = "crowdsec";
            url = appCfg.meta.internalUrl;
            username = cfg.dashboardReader.username;
            password = "{{HOMEPAGE_FILE_CROWDSEC_PASSWORD}}";
          }
        );
      };

      gatus-ext = mkIf cfg.remoteAgent.enable {
        baseUrl = mkDefault "http://${stack}:${appCfg.meta.metricsPort}";
      };
    };
  };
}
