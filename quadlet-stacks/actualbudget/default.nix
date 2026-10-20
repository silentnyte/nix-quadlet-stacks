# Stack docs: <https://actualbudget.org/docs/install/docker>
# Configuration docs: <https://actualbudget.org/docs/config/>
# Authelia OIDC docs: <https://www.authelia.com/integration/openid-connect/clients/actual-budget/>
# Actual Budget OAuth docs: <https://actualbudget.org/docs/config/oauth-auth/>
{
  config,
  lib,
  pkgs,
  systemInfo,
  stackCommon,
  ...
}:
with lib; let
  stack = "actualbudget";
  stackMeta = {
    displayName = "Actual Budget";
    group = "Finance";
    description = "Privacy-first personal finance app and sync server";
  };

  cfg = config.hmStacks.${stack};
  appCfg = config.virtualisation.quadlet.containers.${stack};
  dataDir = "${stackCommon.stacksDataDir}/${stack}";

  json = pkgs.formats.json {};
in {
  imports = [./oidc.nix];

  options.hmStacks.${stack} = {
    enable = mkEnableOption stackMeta.displayName;

    # renovate: datasource=docker depName=ghcr.io/actualbudget/actual-server
    imageVersion = mkOption {
      type = types.str;
      default = "26.10.0";
      description = "The container image tag for actual-server.";
    };

    uploadFileSizeLimitMB = mkOption {
      type = types.int;
      default = 20;
      description = "Maximum size in megabytes for sync file uploads.";
    };

    trustedProxies = mkOption {
      type = types.listOf types.str;
      default = [
        "127.0.0.1"
        "${systemInfo.containerSubnet}.11"
      ];
      description = "List of IP addresses or CIDR blocks for trusted reverse proxies.";
    };

    settingsFile = mkOption {
      type = types.nullOr json.type;
      default = null;
      apply = s:
        if (s != null && isAttrs s)
        then (json.generate "config.json" s)
        else s;
      description = ''
        Optional structured JSON configuration settings for Actual Budget.
        If provided, the file will be copied to the data directory via stack-files.
      '';
    };
  };

  config = mkIf cfg.enable {
    virtualisation.quadlet.containers.${stack} = {
      backup-ext = {
        type = "sqlite";
        paths = [
          "${dataDir}/server-files/account.sqlite"
          "${dataDir}/user-files/*.sqlite"
        ];
      };

      meta =
        stackMeta
        // {
          port = mkDefault "5006";
          subdomain = mkDefault "budget";
          icon = mkDefault "actual-budget";
          healthPath = mkDefault "/health";
          healthConditions = mkDefault [
            "[STATUS] == 200"
            "[BODY].status == UP"
          ];
        };

      stack-files = mkIf (cfg.settingsFile != null) [
        "${cfg.settingsFile}:${dataDir}/config.json"
      ];

      containerConfig = {
        image = "ghcr.io/actualbudget/actual-server:${cfg.imageVersion}";

        healthCmd = "node src/scripts/health-check.js";

        volumes = [
          "${dataDir}:/data:rw"
        ];

        environments = {
          ACTUAL_DATA_DIR = "/data";
          ACTUAL_PORT = appCfg.meta.port;
          ACTUAL_UPLOAD_FILE_SYNC_SIZE_LIMIT_MB = toString cfg.uploadFileSizeLimitMB;
          ACTUAL_TRUSTED_PROXIES = concatStringsSep "," cfg.trustedProxies;
        };
      };
    };
  };
}
