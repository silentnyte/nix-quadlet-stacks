# Stack docs: <https://www.navidrome.org/docs/usage/configuration/options/>
{
  config,
  lib,
  stackCommon,
  ...
}:
with lib; let
  stack = "navidrome";
  stackMeta = {
    displayName = "Navidrome";
    group = "Media & Downloads";
    description = "Music Server and Streamer";
  };

  cfg = config.hmStacks.${stack};
  appCfg = config.virtualisation.quadlet.containers.${stack};
  dataDir = "${stackCommon.stacksDataDir}/${stack}";
  musicDir = "${stackCommon.stacksMediaDir}/music";
in {
  options.hmStacks.${stack} = {
    enable = mkEnableOption stackMeta.displayName;

    # renovate: datasource=docker depName=docker.io/deluan/navidrome
    imageVersion = mkOption {
      type = types.str;
      default = "0.64.2";
      description = "The specific container image tag/version to deploy.";
    };
  };

  config = mkIf cfg.enable {
    virtualisation.quadlet.containers.${stack} = {
      meta =
        stackMeta
        // {
          port = mkDefault "4533";
          healthPath = mkDefault "/ping";
        };

      containerConfig = {
        image = "docker.io/deluan/navidrome:${cfg.imageVersion}";

        healthCmd = "curl -fsS -o /dev/null --connect-timeout 2 --max-time 3 --noproxy '*' http://127.0.0.1:${appCfg.meta.port}${appCfg.meta.healthPath}";

        volumes = [
          "${dataDir}/data:/data:rw"
          "${musicDir}:/music:ro"
        ];

        environments =
          {
            ND_BASEURL = appCfg.meta.externalUrl;
          }
          // optionalAttrs config.hmStacks.authelia.enable {
            ND_EXTAUTH_TRUSTEDSOURCES = "0.0.0.0/0";
            ND_ENABLEUSEREDITING = "false";
          };

        labels = mkIf config.hmStacks.authelia.enable {
          # Subsonic router with basicauth middleware
          # PathPrefix(`/rest/`) but NOT the "NavidromeUI" client
          "traefik.http.routers.navidrome-subsonic.rule" = "Host(`${appCfg.meta.externalHost}`) && PathPrefix(`/rest/`) && !Query(`c`, `NavidromeUI`)";
          "traefik.http.routers.navidrome-subsonic.entrypoints" = "websecure";
          "traefik.http.routers.navidrome-subsonic.middlewares" = "authelia-basic@file";
          "traefik.http.routers.navidrome-subsonic.tls" = "true";
        };
      };

      # FIXME(navidrome): Widget API needs a token
      # <https://gethomepage.dev/widgets/services/navidrome/>

      # Go to Navidrome
      # Log in
      # Open Inspect Element
      # Look for the "Storage" tab
      # Look for Local Storage and inside it, you should see your domain, press it
      # Look for the key "subsonic-salt" and copy the value
      # <https://github.com/gethomepage/homepage/discussions/1364>

      # homepage-ext.widget = mkDefault {
      #   type = "navidrome";
      #   user = username;
      #   token = token; #md5(password + salt)
      #   salt = randomsalt;
      # };

      authelia-ext = {
        enable = true;
      };
    };
  };
}
