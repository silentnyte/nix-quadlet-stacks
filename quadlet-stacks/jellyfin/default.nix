# Stack docs: <https://docs.linuxserver.io/images/docker-jellyfin/>
#
# ### OIDC Configuration
# Authelia Client Documentation: <https://www.authelia.com/integration/openid-connect/clients/jellyfin/>
#
# To enable SSO in the Jellyfin Web UI, install the SSO plugin using this repository manifest:
# - **jellyfin-plugin-sso**: [manifest](https://raw.githubusercontent.com/9p4/jellyfin-plugin-sso/manifest-release/manifest.json)
#   - Repository: [9p4/jellyfin-plugin-sso](https://github.com/9p4/jellyfin-plugin-sso)
#
# ### Plugin Management
#
# You can install plugins using these resources:
# - **awesome-jellyfin**: [awesome-jellyfin/awesome-jellyfin](https://github.com/awesome-jellyfin/awesome-jellyfin)
# - **jyourstone**: [manifest](https://raw.githubusercontent.com/jyourstone/jellyfin-plugin-manifest/main/manifest.json)
#   - [jyourstone/jellyfin-smartlists-plugin](https://github.com/jyourstone/jellyfin-smartlists-plugin)
# - **iamparadox**: [manifest](https://www.iamparadox.dev/jellyfin/plugins/manifest.json)
#   - [IAmParadox27/jellyfin-plugin-file-transformation](https://github.com/IAmParadox27/jellyfin-plugin-file-transformation)
#   - [IAmParadox27/jellyfin-plugin-pages](https://github.com/IAmParadox27/jellyfin-plugin-pages)
#
# > [!IMPORTANT]
# > Always restart the container after enabling a new plugin.
#
# ### Database Optimization
#
# The built-in **Optimize database** scheduled task runs every 6 hours by default and
# executes `VACUUM` on the full `jellyfin.db`. To reduce disk write churn, change its
# schedule to daily or weekly in **Dashboard -> Scheduled Tasks -> Optimize database**,
# or update it via Jellyfin's REST API (`POST /ScheduledTasks/{taskId}/Triggers`) using
# an API key after startup.
{
  config,
  lib,
  stackCommon,
  ...
}:
with lib; let
  stack = "jellyfin";
  stackMeta = {
    displayName = "Jellyfin";
    group = "Media & Downloads";
    description = "Media Server";
  };

  cfg = config.hmStacks.${stack};
  appCfg = config.virtualisation.quadlet.containers.${stack};
  dataDir = "${stackCommon.stacksDataDir}/${stack}";
  mediaDir = "${stackCommon.stacksMediaDir}";
in {
  imports = [./oidc.nix];

  options.hmStacks.${stack} = {
    enable = mkEnableOption stackMeta.displayName;

    # renovate: datasource=docker depName=lscr.io/linuxserver/jellyfin
    imageVersion = mkOption {
      type = types.str;
      default = "10.11.11";
      description = "The specific container image tag/version to deploy.";
    };
  };

  config = mkIf cfg.enable {
    virtualisation.quadlet.containers.${stack} = {
      backup-ext = {
        type = "sqlite";
        paths = ["${dataDir}/data/data/jellyfin.db"];
      };

      meta =
        stackMeta
        // {
          port = mkDefault "8096";
          healthPath = mkDefault "/health";
        };

      containerConfig = {
        image = "lscr.io/linuxserver/jellyfin:${cfg.imageVersion}";

        # linuxserver.io uses s6-overlay, which must run as PID 1
        runInit = false;

        healthCmd = "curl -fsS -o /dev/null --connect-timeout 2 --max-time 3 --noproxy '*' http://127.0.0.1:${appCfg.meta.port}${appCfg.meta.healthPath}";

        # devices = ["/dev/dri:/dev/dri"];

        volumes = [
          "${dataDir}:/config:rw"
          "${mediaDir}:/media:ro"
        ];

        environments = {
          # FIXME(UID): These need to be set to 0 for correct file permissions
          PUID = "0";
          PGID = "0";
          JELLYFIN_PublishedServerUrl = appCfg.meta.externalUrl;
        };
      };
    };
  };
}
