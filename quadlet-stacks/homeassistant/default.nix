# Stack docs: <https://www.home-assistant.io/docs/>
#
# ### Custom Components Management:
# - **HACS (`customComponents.hacs`)**: Bootstrapped declaratively by Nix if not already
#   present in `custom_components/hacs`. Once installed, Nix leaves the directory untouched
#   so HACS can self-update via the Home Assistant UI.
#   Docs: <https://www.hacs.xyz/docs/use/download/download/#to-download-hacs-container>
#
# - **OIDC (`customComponents.oidc` / `hass-oidc-auth`)**: Strictly version-managed and pinned
#   by Nix. Because authentication is required at boot, updating and rollbacks are kept declarative
#   in Nix to avoid lockout risks.
#   Integration: <https://github.com/christiaangoossens/hass-oidc-auth>
#   Authelia Provider Docs: <https://github.com/christiaangoossens/hass-oidc-auth/blob/main/docs/provider-configurations/authelia.md>
#   Configuration Docs: <https://github.com/christiaangoossens/hass-oidc-auth/blob/main/docs/configuration.md>
#
{
  config,
  lib,
  pkgs,
  systemInfo,
  stackCommon,
  ...
}:
with lib; let
  stack = "homeassistant";
  stackMeta = {
    displayName = "Home Assistant";
    group = "Automation";
    description = "Controls and automates smart home devices";
  };

  cfg = config.hmStacks.${stack};
  appCfg = config.virtualisation.quadlet.containers.${stack};
  configDir = "${stackCommon.stacksConfigDir}/${stack}";

  yaml = pkgs.formats.yaml {};

  provisionHttpScript = pkgs.callPackage ./provision-http.nix {
    inherit cfg configDir;
  };

  hasCustomComponents = cfg.customComponents.hacs.enable || cfg.customComponents.oidc.enable;

  provisionCustomComponentsScript = pkgs.callPackage ./provision-custom-components.nix {
    inherit cfg configDir;
  };
in {
  imports = [
    ./oidc.nix
  ];

  options.hmStacks.${stack} = {
    enable = mkEnableOption stackMeta.displayName;

    # renovate: datasource=docker depName=ghcr.io/home-assistant/home-assistant
    imageVersion = mkOption {
      type = types.str;
      default = "2026.10.4";
      description = "The specific container image tag/version to deploy.";
    };

    settings = mkOption {
      inherit (yaml) type;
      default = {};
      description = ''
        Structured configuration settings for ${stackMeta.displayName}.
        These values are merged and provided to the container via `settingsFile`.

        <https://www.home-assistant.io/docs/configuration/>
      '';
    };

    settingsFile = mkOption {
      type = types.nullOr types.path;
      default =
        if cfg.settings != {}
        then let
          rawYaml = yaml.generate "raw-configuration.yaml" cfg.settings;
        in
          # Strip quotes around Home Assistant custom tags (!env_var, !secret) added by the YAML serializer
          pkgs.runCommand "configuration.yaml" {} ''
            sed "s|'!env_var \(.*\)'|!env_var \1|g; s|'!secret \(.*\)'|!secret \1|g" "${rawYaml}" > "$out"
          ''
        else null;
      description = ''
        Generated configuration YAML file mounted into Home Assistant as `configuration.yaml`.
      '';
    };

    trustedProxies = mkOption {
      type = types.listOf types.str;
      default = [
        "127.0.0.1/32"
        "::1/128"
        "${systemInfo.hostIP}/32"
        "${systemInfo.containerSubnet}.0/24"
      ];
      description = "List of trusted reverse proxy IP addresses or subnets (in CIDR notation) to allow in Home Assistant's HTTP configuration (`.storage/http`).";
    };

    customComponents.hacs = {
      enable = mkOption {
        type = types.bool;
        default = cfg.customComponents.hacs.version != null && cfg.customComponents.hacs.hash != null;
        description = "Whether to install HACS (enabled automatically when version and hash are set).";
      };

      version = mkOption {
        type = types.nullOr types.str;
        default = null;
        description = "HACS release version.";
      };

      hash = mkOption {
        type = types.nullOr types.str;
        default = null;
        description = "SRI hash for HACS release zip.";
      };
    };
  };

  config = mkIf cfg.enable {
    # <https://www.home-assistant.io/integrations/default_config/>
    hmStacks.${stack}.settings = mapAttrs (_: mkDefault) {
      # default_config = {};
      assist_pipeline = {};
      # bluetooth = {};
      cloud = {};
      conversation = {};
      # dhcp = {};
      energy = {};
      go2rtc = {};
      history = {};
      homeassistant_alerts = {};
      logbook = {};
      media_source = {};
      mobile_app = {};
      my = {};
      ssdp = {};
      stream = {};
      sun = {};
      usage_prediction = {};
      usb = {};
      webhook = {};
      zeroconf = {};
      # Optimize recorder to prevent eMMC/NVMe wear
      recorder = {
        commit_interval = 30; # Batch DB writes to every 30 seconds
        purge_keep_days = 7;
        exclude = {
          domains = ["updater"];
          entity_globs = ["sensor.*_linkquality" "sensor.*_rssi"];
        };
      };
    };

    hmStacks.traefik.extraDynamicConfig = {
      http = {
        routers.${stack} = {
          rule = "Host(`${appCfg.meta.subdomain}.${systemInfo.domain}`)";
          service = stack;
          entryPoints = [
            "websecure"
            "websecure-internal"
          ];
          tls = {};
          middlewares = ["private-chain@file"];
        };
        services.${stack} = {
          loadBalancer = {
            servers = [
              {url = "http://host.containers.internal:${appCfg.meta.port}";}
            ];
          };
        };
      };
    };

    virtualisation.quadlet.containers.${stack} = {
      meta =
        stackMeta
        // {
          icon = mkDefault "home-assistant";
          port = mkDefault "8123";
          subdomain = mkDefault "ha";
          healthPath = mkDefault "/static/icons/favicon.ico";
          internalHost = "host.containers.internal";
        };

      serviceConfig.ExecStartPre =
        (optional (cfg.trustedProxies != []) (getExe provisionHttpScript))
        ++ (optional hasCustomComponents (getExe provisionCustomComponentsScript));

      stack-files =
        optional (cfg.settingsFile != null) "${cfg.settingsFile}:${configDir}/configuration.yaml:0644";

      unitConfig.After = ["traefik.service"];

      containerConfig = {
        image = "ghcr.io/home-assistant/home-assistant:${cfg.imageVersion}";

        # home-assistant uses s6-overlay, which must run as PID 1
        runInit = false;

        # `lib.mkForce` is intentionally required here:
        # - `stack-defaults.nix` uses `mkBefore` (priority 100) on `networks` and `addHosts` so extension modules
        #   (`socket-proxy-ext`) concatenate lists rather than overwriting `traefik-proxy`.
        # - Because Podman prohibits mixing `"host"` networking or `publishPorts` with bridge networks,
        #   host-networked containers must use `mkForce` to replace the default list instead of merging.
        networks = lib.mkForce ["host"];

        addHosts = lib.mkForce [
          "auth.${systemInfo.domain}:127.0.0.1"
        ];

        healthCmd = "curl -fsS -o /dev/null --connect-timeout 2 --max-time 3 --noproxy '*' http://127.0.0.1:${appCfg.meta.port}${appCfg.meta.healthPath}";
        healthStartupRetries = 25;

        volumes = [
          "${configDir}:/config:rw"
        ];

        addGroups = ["keep-groups"];
      };

      traefik-ext.enable = false;

      # Health check endpoint uses port 4357, not 8123
      # gatus-ext.baseUrl = mkDefault "http://${stack}:4357";
    };
  };
}
