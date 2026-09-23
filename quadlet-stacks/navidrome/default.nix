# Stack docs: <https://www.navidrome.org/docs/usage/configuration/options/>
{
  config,
  lib,
  stackCommon,
  ...
}:
with lib; let
  stack = "navidrome";
  stackMetadata = {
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
    enable = mkEnableOption stackMetadata.displayName;

    imageVersion = mkOption {
      type = types.str;
      default = "latest";
      description = "The specific container image tag/version to deploy.";
    };

    port = mkOption {
      type = types.str;
      default = "4533";
      description = "The internal container port exposed to the reverse proxy or network.";
    };
  };

  config = mkIf cfg.enable {
    virtualisation.quadlet.containers.${stack} = {
      inherit stackMetadata;

      containerConfig = {
        image = "docker.io/deluan/navidrome:${cfg.imageVersion}";

        # userns = "keep-id";
        # user = "1000:100";

        volumes = [
          "${dataDir}/data:/data:rw"
          "${musicDir}:/music:ro"
        ];

        environments =
          {
            ND_BASEURL = appCfg.traefik-ext.url;
          }
          // optionalAttrs config.hmStacks.authelia.enable {
            ND_EXTAUTH_TRUSTEDSOURCES = "0.0.0.0/0";
            ND_ENABLEUSEREDITING = "false";
          };

        labels = mkIf config.hmStacks.authelia.enable {
          # Subsonic router with basicauth middleware
          # PathPrefix(`/rest/`) but NOT the "NavidromeUI" client
          "traefik.http.routers.navidrome-subsonic.rule" = "Host(`${appCfg.traefik-ext.host}`) && PathPrefix(`/rest/`) && !Query(`c`, `NavidromeUI`)";
          "traefik.http.routers.navidrome-subsonic.entrypoints" = "websecure";
          "traefik.http.routers.navidrome-subsonic.middlewares" = "authelia-basic@file";
          "traefik.http.routers.navidrome-subsonic.tls" = "true";
        };
      };

      traefik-ext = {
        enable = true;
        inherit (cfg) port;
      };

      homepage-ext = {
        enable = true;
        # FIXME(navidrome): Widget API needs a token
        # <https://gethomepage.dev/widgets/services/navidrome/>

        # Go to Navidrome
        # Log in
        # Open Inspect Element
        # Look for the "Storage" tab
        # Look for Local Storage and inside it, you should see your domain, press it
        # Look for the key "subsonic-salt" and copy the value
        # <https://github.com/gethomepage/homepage/discussions/1364>

        # widget = mkDefault {
        #   type = "navidrome";
        #   user = username;
        #   token = token; #md5(password + salt)
        #   salt = randomsalt;
        # };
      };

      gatus-ext = {
        enable = true;
      };

      authelia-ext = {
        enable = true;
      };
    };
  };
}
