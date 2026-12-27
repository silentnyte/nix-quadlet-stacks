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
in {
  imports = [
    ./oidc.nix
    ./provision-config.nix
    ./provision-custom-components.nix
    ./provision-http.nix
  ];

  options.hmStacks.${stack} = {
    enable = mkEnableOption stackMeta.displayName;

    # renovate: datasource=docker depName=ghcr.io/home-assistant/home-assistant
    imageVersion = mkOption {
      type = types.str;
      default = "2026.12.3";
      description = "The specific container image tag/version to deploy.";
    };

    enableHacs = mkOption {
      type = types.bool;
      default = true;
      description = "Whether to bootstrap the HACS custom component.";
    };
  };

  config = mkIf cfg.enable {
    hmStacks.${stack}.customComponents.hacs = mkIf cfg.enableHacs {
      # renovate: datasource=github-releases depName=hacs/integration
      version = mkDefault "2.0.5";
      hash = mkDefault "sha256-iMomioxH7Iydy+bzJDbZxt6BX31UkCvqhXrxYFQV8Gw=";
      manageVersion = mkDefault false;
      url = mkDefault "https://github.com/hacs/integration/releases/download/${cfg.customComponents.hacs.version}/hacs.zip";
    };

    hmStacks.traefik.extraDynamicConfig = {
      http = {
        routers.${stack} = {
          rule = "Host(`${appCfg.meta.subdomain}.${config.hmStacks.traefik.domain}`)";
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
          hostNetwork = true;
        };

      unitConfig.After = ["traefik.service"];

      containerConfig = {
        image = "ghcr.io/home-assistant/home-assistant:${cfg.imageVersion}";

        # home-assistant uses s6-overlay, which must run as PID 1
        runInit = false;

        # Host networking is injected by `stack-defaults.nix` via `meta.hostNetwork = true`.
        addHosts = lib.mkForce [
          "auth.${config.hmStacks.traefik.domain}:127.0.0.1"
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
