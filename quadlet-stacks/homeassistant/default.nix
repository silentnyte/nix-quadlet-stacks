# Stack docs: <https://www.home-assistant.io/docs/>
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
  configDir = "${stackCommon.stacksConfigDir}/${stack}";
in {
  options.hmStacks.${stack} = {
    enable = mkEnableOption stackMeta.displayName;

    imageVersion = mkOption {
      type = types.str;
      default = "stable";
      description = "The specific container image tag/version to deploy.";
    };
  };

  config = mkIf cfg.enable {
    virtualisation.quadlet.containers.${stack} = {
      meta =
        stackMeta
        // {
          port = mkDefault "8123";
          subdomain = mkDefault "ha";
          healthPath = mkDefault "/";
          healthConditions = mkDefault [
            "[STATUS] == 200"
            "[BODY] == contains(Healthy)"
            "[BODY] == contains(Connected)"
          ];
        };

      containerConfig = {
        image = "ghcr.io/home-assistant/home-assistant:${cfg.imageVersion}";

        volumes = [
          "${configDir}:/config:rw"
        ];

        environments = {
        };
      };

      # Health check endpoint uses port 4357, not 8123
      gatus-ext.baseUrl = mkDefault "http://${stack}:4357";
    };
  };
}
