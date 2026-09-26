# Stack docs: <https://www.home-assistant.io/docs/>
{
  config,
  lib,
  pkgs,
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
  configDir = "${stackCommon.stacksConfigDir}/${stack}";

  yaml = pkgs.formats.yaml {};
in {
  options.hmStacks.${stack} = {
    enable = mkEnableOption stackMeta.displayName;

    imageVersion = mkOption {
      type = types.str;
      default = "stable";
      description = "The specific container image tag/version to deploy.";
    };

    settingsFile = mkOption {
      type = types.nullOr yaml.type;
      default = null;
      apply = settings:
        if settings != null
        then yaml.generate "configuration.yaml" settings
        else null;
      description = ''
        Structured configuration settings for ${stackMeta.displayName}.
        These values are serialized to YAML and provided to the container as `configuration.yaml`.
        If you want to configure settings entirely through the UI without a managed configuration file, set this option to `null`.

        <https://www.home-assistant.io/docs/configuration/>
      '';
    };

    settings = mkOption {
      type = types.nullOr yaml.type;
      default = null;
      description = ''
        Alias for `settingsFile`.
      '';
    };

    # FIXME(homeassistant): Dbus patch is not working
    enableDbusPatch = mkOption {
      type = types.bool;
      default = false;
      description = "Whether to deploy the DBus user namespace patch for Bluetooth support in rootless containers.";
    };

    enableDhcpWatcher = mkOption {
      type = types.bool;
      default = true;
      description = "Whether to enable the DHCP discovery watcher (grants the CAP_NET_RAW capability to allow discovery of new devices on the network).";
    };
  };

  config = mkIf cfg.enable {
    hmStacks.${stack}.settingsFile = mkDefault (
      if cfg.settings != null
      then cfg.settings
      else
        {
          default_config = {};
        }
        // optionalAttrs cfg.enableDbusPatch {
          dbus_userns_patch = {};
        }
        // optionalAttrs (!cfg.enableDhcpWatcher) {
          dhcp = false;
        }
    );

    virtualisation.quadlet.containers.${stack} = {
      meta =
        stackMeta
        // {
          icon = mkDefault "home-assistant";
          port = mkDefault "8123";
          subdomain = mkDefault "ha";
          healthPath = mkDefault "/";
          healthConditions = mkDefault [
            "[STATUS] == 200"
            "[BODY] == contains(Healthy)"
            "[BODY] == contains(Connected)"
          ];
        };

      stack-files =
        (optional (cfg.settingsFile != null) "${cfg.settingsFile}:${configDir}/configuration.yaml:0644")
        ++ (optionals cfg.enableDbusPatch (import ./settings-dbus-patch.nix {inherit pkgs configDir;}));

      unitConfig.After = ["traefik.service"];

      containerConfig = {
        image = "ghcr.io/home-assistant/home-assistant:${cfg.imageVersion}";

        volumes = [
          "${configDir}:/config:rw"
          "/run/dbus:/run/dbus:ro"
        ];

        addGroups = ["keep-groups"];

        addCapabilities = optionals cfg.enableDhcpWatcher ["CAP_NET_RAW"];
      };

      # Health check endpoint uses port 4357, not 8123
      gatus-ext.baseUrl = mkDefault "http://${stack}:4357";
    };
  };
}
