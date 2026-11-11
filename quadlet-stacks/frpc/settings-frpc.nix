{
  lib,
  cfg,
  stackCommon,
  ...
}:
{
  inherit (cfg) serverAddr;
  serverPort = lib.strings.toInt cfg.serverPort;

  transport = {
    tls = {
      enable = cfg.tls.enable;
    };
  };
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
    oidc = {
      clientID = cfg.oidc.clientID;
      clientSecret = "{{ .Envs.FRPC_OIDC_CLIENT_SECRET }}";
      audience = stackCommon.authUrl;
      tokenEndpointURL = "${stackCommon.authUrl}/api/oidc/token";
    };
  };
}
// lib.optionalAttrs (cfg.proxies != {}) {
  proxies = lib.mapAttrsToList (name: proxyCfg:
    {
      inherit name;
    }
    // proxyCfg)
  cfg.proxies;
}
