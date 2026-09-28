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
  systemInfo,
  stackCommon,
  hmUser,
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

  # TODO(crowdsec): Is there a cleaner way to do the hub update?
  timer = {
    Timer = {
      OnCalendar = "01:30";
      Persistent = true;
    };
    Install = {
      WantedBy = ["timers.target"];
    };
  };

  provisionHubUpdateScript = pkgs.callPackage ./provision-hub-update.nix {
    inherit stack;
  };

  job = {
    Service = {
      Type = "oneshot";
      ExecStart = getExe provisionHubUpdateScript;
    };
  };
in {
  imports = [
    (import ../docker-socket-proxy/mkSocketProxyOptionModule.nix {
      inherit stack;
    })
    ./remote-agent.nix
  ];

  options.hmStacks.${stack} = {
    enable = mkEnableOption stackMeta.displayName;

    imageVersion = mkOption {
      type = types.str;
      default = "latest-alpine-rootless";
      description = "The specific container image tag/version to deploy.";
    };

    lapiHost = mkOption {
      type = types.str;
      default = "${stack}:${appCfg.meta.port}";
      description = "Host of the CrowdSec LAPI server.";
    };

    lapiScheme = mkOption {
      type = types.str;
      default = "http";
      description = "Scheme of the CrowdSec LAPI server (http or https).";
    };

    agentUsername = mkOption {
      type = types.path;
      example = config.sops.secrets."${stack}/agent_username".path;
      description = "Agent username for API access";
    };

    agentPassword = mkOption {
      type = types.path;
      example = config.sops.secrets."${stack}/agent_password".path;
      description = "Agent password for API access";
    };

    noHubUpgrade = mkOption {
      type = types.bool;
      default = true;
      description = ''
        Disable automatic CrowdSec Hub updates and upgrades on container start.
        Prevents long startup delays (~90s on slower/ARM devices) that cause Traefik to race ahead and fail bouncer healthchecks.
        Scheduled updates continue to run via the crowdsec-upgrade systemd timer.
      '';
    };

    settingsFile = mkOption {
      inherit (yaml) type;
      default = {};
      description = ''
        Structured configuration settings for ${stackMeta.displayName}.
        These values are serialized to YAML and provided to the container.

        <https://docs.crowdsec.net/docs/configuration/crowdsec_configuration/>
      '';
      apply = yaml.generate "config.yaml.local";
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

    traefikBouncer = {
      enable = mkOption {
        type = types.bool;
        default = cfg.enable && config.hmStacks.traefik.enable;
        description = ''
          Enable CrowdSec bouncer for Traefik.
          This adds the CrowdSec bouncer plugin to Traefik and automatically adds it to the public middleware.
          Requires traefik to be enabled.
        '';
      };

      pluginVersion = mkOption {
        type = types.str;
        default = "v1.5.1";
        description = "The specific container image tag/version to deploy for bouncer plugin.";
      };

      key = mkOption {
        type = types.path;
        example = config.sops.secrets."${stack}/bouncer_key_traefik".path;
        description = "Bouncer key for Traefik plugin.";
      };

      clientTrustedIPs = mkOption {
        type = types.listOf types.str;
        default = ["192.0.2.1/16" "172.16.0.0/12" "192.168.0.0/16"];
        description = "List of trusted IPs for Traefik bouncer.";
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
      settingsAcquisFile = mkOption {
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
              // optionalAttrs (settings.source == "docker" && cfg.useSocketProxy) {
                docker_host = cfg.socketHost;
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
    ];

    hmStacks.${stack} = {
      settingsFile = mkDefault {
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
      acquis.collections = ["crowdsecurity/http-cve" "crowdsecurity/whitelist-good-actors"];
    };

    # Configure Traefik dynamic config
    hmStacks.traefik = mkIf cfg.traefikBouncer.enable {
      dynamicConfig = mkDefault {
        http.middlewares.crowdsec-bouncer.plugin.crowdsec-bouncer = {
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
          # TODO(crowdsec): Add Lapi TLS key
          crowdsecLapiTLSInsecureVerify = true;
          clientTrustedIPs = cfg.traefikBouncer.clientTrustedIPs;
        };
        http.middlewares.public-chain.chain.middlewares = mkOrder 10 ["crowdsec-bouncer"];
        http.middlewares.private-chain.chain.middlewares = mkOrder 10 ["crowdsec-bouncer"];
      };

      # Add bouncer plugin to Traefik static config
      settingsTraefikFile = {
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
      unitConfig = mkIf (!cfg.remoteAgent.enable) {
        Wants = ["wait-for-crowdsec.service"];
        After = ["wait-for-crowdsec.service"];
      };
    };

    # Pass api key to homepage container
    virtualisation.quadlet.containers.homepage = mkIf (config.hmStacks.homepage.enable or false) {
      stack-secrets = {
        "agent_username" = {source = cfg.agentUsername;};
        "agent_password" = {source = cfg.agentPassword;};
      };

      containerConfig.environments = {
        HOMEPAGE_FILE_AGENT_USERNAME = "/run/secrets/agent_username";
        HOMEPAGE_FILE_AGENT_PASSWORD = "/run/secrets/agent_password";
      };
    };

    systemd.user = {
      timers."crowdsec-upgrade" = timer;
      services."crowdsec-upgrade" = job;
    };

    virtualisation.quadlet.containers.${stack} = {
      meta =
        stackMeta
        // {
          port = mkDefault "8080";
          subdomain = mkDefault "${stack}.${systemInfo.subdomain}";
          metricsPort = mkDefault "6060";
          healthPath = mkDefault (
            if cfg.remoteAgent.enable
            then "/metrics"
            else "/health"
          );
          healthConditions = mkDefault (
            if cfg.remoteAgent.enable
            then ["[STATUS] == 200"]
            else [
              "[STATUS] == 200"
              "[BODY].status == up"
            ]
          );
        };

      unitConfig = {
        Wants =
          optional config.hmStacks.docker-socket-proxy.enable "docker-socket-proxy.service";
        After =
          optional config.hmStacks.docker-socket-proxy.enable "docker-socket-proxy.service";
      };

      stack-secrets =
        {
          "agent_username" = {
            source = cfg.agentUsername;
            type = "env";
            target = "AGENT_USERNAME";
          };
          "agent_password" = {
            source = cfg.agentPassword;
            type = "env";
            target = "AGENT_PASSWORD";
          };
        }
        // optionalAttrs (cfg.traefikBouncer.enable && !cfg.remoteAgent.enable) {
          "bouncer_key_traefik" = {source = cfg.traefikBouncer.key;};
        };

      stack-files =
        [
          "${cfg.settingsFile}:${configDir}/config.yaml.local"
        ]
        ++ (mapAttrsToList (acquisName: file: "${file}:${configDir}/acquis.d/${acquisName}.yaml") cfg.acquis.settingsAcquisFile);

      containerConfig =
        {
          image = "docker.io/crowdsecurity/crowdsec:${cfg.imageVersion}";

          # userns = "keep-id";

          volumes = [
            "${dataDir}:/var/lib/crowdsec/data:rw"
            "${configDir}:/etc/crowdsec:rw"
          ];

          environments =
            {
              COLLECTIONS = builtins.concatStringsSep " " cfg.acquis.collections;
              LOCAL_API_URL = mkDefault "http://0.0.0.0:8080/"; # Will be correctly overridden by remote-agent module if enabled
              # CAPI_WHITELISTS_PATH = ; # TODO(crowdsec): add whitelist for remote agents
              UID = toString hmUser.uid;
              GID = toString hmUser.gid;
            }
            // optionalAttrs cfg.noHubUpgrade {
              # Skip Hub update/upgrade on container startup to prevent boot delay and race with Traefik.
              # Hub updates are handled by the daily crowdsec-upgrade timer.
              NO_HUB_UPGRADE = "true";
            }
            // optionalAttrs (cfg.traefikBouncer.enable && !cfg.remoteAgent.enable) {
              BOUNCER_KEY_TRAEFIK_FILE = "/run/secrets/bouncer_key_traefik";
            };
        }
        // lib.optionalAttrs config.hmStacks.traefik.enable {
          networks = ["${config.hmStacks.traefik.network.name}:ip=${config.hmStacks.traefik.network.subnet}.12"] ++ (optional cfg.useSocketProxy "docker-socket-proxy");
        };

      traefik-ext = {
        useBaseMiddleware = false;
        extraMiddleware = ["ipwhitelist-internal" "security-headers"];
      };

      homepage-ext = {
        hideVisitURL = stackCommon.grafanaUrl == null;
        href =
          if stackCommon.grafanaUrl != null
          then "${stackCommon.grafanaUrl}/d/${stack}"
          else "";
        # FIXME(crowdsec): homepage api shows `cscli alerts list -a` it should not use `-a`
        widget = mkDefault (
          if cfg.remoteAgent.enable
          then null
          else {
            type = "crowdsec";
            url = appCfg.meta.internalUrl;
            username = "{{HOMEPAGE_FILE_AGENT_USERNAME}}";
            password = "{{HOMEPAGE_FILE_AGENT_PASSWORD}}";
          }
        );
      };

      gatus-ext = mkIf cfg.remoteAgent.enable {
        baseUrl = mkDefault "http://${stack}:${appCfg.meta.metricsPort}";
      };
    };
  };
}
