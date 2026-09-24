# Stack docs: <https://docs.n8n.io/>
{
  config,
  lib,
  stackCommon,
  ...
}:
with lib; let
  stack = "n8n";
  stackMeta = {
    displayName = "n8n";
    group = "Automation";
    description = "Automates workflows using a visual editor";
  };

  cfg = config.hmStacks.${stack};
  appCfg = config.virtualisation.quadlet.containers.${stack};
  dataDir = "${stackCommon.stacksDataDir}/${stack}";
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
          port = mkDefault "5678";
          healthPath = mkDefault "/health";
          healthConditions = mkDefault [
            "[STATUS] == 200"
            "[BODY] == OK"
          ];
        };

      containerConfig = {
        image = "docker.io/n8nio/n8n:${cfg.imageVersion}";

        volumes = [
          "${dataDir}:/home/node/.n8n:rw"
        ];

        environments = {
          N8N_PORT = appCfg.meta.port;
        };
      };
    };
  };
}
