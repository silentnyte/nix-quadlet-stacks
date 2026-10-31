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

    # renovate: datasource=docker depName=ghcr.io/n8n-io/n8n
    imageVersion = mkOption {
      type = types.str;
      default = "2.45.3";
      description = "The specific container image tag/version to deploy.";
    };
  };

  config = mkIf cfg.enable {
    virtualisation.quadlet.containers.${stack} = {
      backup-ext = {
        type = "sqlite";
        paths = ["${dataDir}/database.sqlite"];
      };

      meta =
        stackMeta
        // {
          port = mkDefault "5678";
          healthPath = mkDefault "/healthz";
        };

      containerConfig = {
        image = "ghcr.io/n8n-io/n8n:${cfg.imageVersion}";

        # Reap orphaned child processes from workflow command execution and forward signals cleanly
        runInit = true;

        userns = "keep-id";
        user = "1000:100";

        healthCmd = "wget -q -O /dev/null -T 3 -t 1 -Y off -nv http://127.0.0.1:${appCfg.meta.port}${appCfg.meta.healthPath}";

        volumes = [
          "${dataDir}:/home/node/.n8n:rw"
        ];

        environments = {
          N8N_PORT = appCfg.meta.port;
          DB_TYPE = "sqlite";
          N8N_EDITOR_BASE_URL = appCfg.meta.externalUrl;
          N8N_DIAGNOSTICS_ENABLED = "false";
        };
      };
    };
  };
}
