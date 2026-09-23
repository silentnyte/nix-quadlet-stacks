# Stack docs: <https://www.home-assistant.io/docs/>
{
  config,
  lib,
  stackCommon,
  ...
}:
with lib; let
  stack = "homeassistant";
  stackMetadata = {
    displayName = "Home Assistant";
    group = "Automation";
    description = "Controls and automates smart home devices";
  };

  cfg = config.hmStacks.${stack};
  configDir = "${stackCommon.stacksConfigDir}/${stack}";
in {
  options.hmStacks.${stack} = {
    enable = mkEnableOption stackMetadata.displayName;

    imageVersion = mkOption {
      type = types.str;
      default = "stable";
      description = "The specific container image tag/version to deploy.";
    };

    port = mkOption {
      type = types.str;
      default = "8123";
      description = "The internal container port exposed to the reverse proxy or network.";
    };
  };

  config = mkIf cfg.enable {
    virtualisation.quadlet.containers.${stack} = {
      inherit stackMetadata;

      containerConfig = {
        image = "ghcr.io/home-assistant/home-assistant:${cfg.imageVersion}";

        volumes = [
          "${configDir}:/config:rw"
        ];

        environments = {
        };
      };

      traefik-ext = {
        enable = true;
        subdomain = "ha";
        inherit (cfg) port;
      };

      homepage-ext = {
        enable = true;
      };

      gatus-ext = {
        enable = true;
        # Health check endpoint uses port 4357, not 8123
        baseUrl = "http://${stack}:4357";
        conditions = [
          "[STATUS] == 200"
          "[BODY] == contains(Healthy)"
          "[BODY] == contains(Connected)"
        ];
      };
    };
  };
}
