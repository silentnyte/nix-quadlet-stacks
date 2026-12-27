{
  lib,
  cfg,
  ...
}:
{
  bindAddr = "0.0.0.0";
  bindPort = lib.strings.toInt cfg.port;

  transport = {
    tls = {
      force = cfg.tls.force;
    };
  };
}
// lib.optionalAttrs (cfg.vhostHTTPPort != null) {
  inherit (cfg) vhostHTTPPort;
}
// lib.optionalAttrs (cfg.vhostHTTPSPort != null) {
  inherit (cfg) vhostHTTPSPort;
}
// lib.optionalAttrs (!cfg.oidc.enable && cfg.token != null) {
  auth = {
    method = "token";
    tokenSource = {
      type = "file";
      file = {
        path = "/run/secrets/frp_token";
      };
    };
  };
}
// lib.optionalAttrs cfg.oidc.enable {
  auth = {
    method = "oidc";
    oidc =
      {
        issuer = cfg.oidc.issuer;
      }
      // lib.optionalAttrs (cfg.oidc.audience != "") {
        audience = cfg.oidc.audience;
      }
      // lib.optionalAttrs cfg.oidc.skipExpiryCheck {
        skipExpiryCheck = true;
      }
      // lib.optionalAttrs cfg.oidc.skipIssuerCheck {
        skipIssuerCheck = true;
      };
  };
}
// lib.optionalAttrs (cfg.allowPorts != []) {
  inherit (cfg) allowPorts;
}
// lib.optionalAttrs cfg.webServer.enable {
  webServer = {
    addr = cfg.webServer.addr;
    port = cfg.webServer.port;
    user = cfg.webServer.adminUser.userName;
    password = "{{ .Envs.FRPS_ADMIN_PASSWORD }}";
  };
}
