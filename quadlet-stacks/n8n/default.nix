# Stack docs: <https://docs.n8n.io/>
{
  config,
  lib,
  stackCommon,
  ...
}:
with lib; let
  stack = "n8n";
  stackMetadata = {
    displayName = "n8n";
    group = "Automation";
    description = "Automates workflows using a visual editor";
  };

  cfg = config.hmStacks.${stack};
  dataDir = "${stackCommon.stacksDataDir}/${stack}";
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
      default = "5678";
      description = "The internal container port exposed to the reverse proxy or network.";
    };
  };

  config = mkIf cfg.enable {
    virtualisation.quadlet.containers.${stack} = {
      inherit stackMetadata;

      containerConfig = {
        image = "docker.io/n8nio/n8n:${cfg.imageVersion}";

        volumes = [
          "${dataDir}:/home/node/.n8n:rw"
        ];

        environments = {
          N8N_PORT = cfg.port;
        };
      };

      traefik-ext = {
        enable = true;
        inherit (cfg) port;
      };

      homepage-ext = {
        enable = true;
      };

      gatus-ext = {
        enable = true;
        endpoint = "/health";
        conditions = [
          "[STATUS] == 200"
          "[BODY] == OK"
        ];
      };
    };
  };
}
