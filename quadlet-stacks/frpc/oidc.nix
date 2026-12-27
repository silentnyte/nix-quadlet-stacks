{
  config,
  lib,
  stackCommon,
  ...
}:
with lib; let
  stack = "frpc";
  cfg = config.hmStacks.${stack};
  oidcCfg = config.hmStacks.authelia.oidc;
  clientID = "frp-${stackCommon.systemName}";
in {
  options.hmStacks.${stack}.oidc = {
    enable = mkEnableOption "OIDC Client Credentials authentication with Authelia for FRP Client";

    clientID = mkOption {
      type = types.str;
      default = clientID;
      description = "OIDC client ID registered with Authelia.";
    };

    clientSecret = mkOption {
      type = types.path;
      default = oidcCfg.defaultClientSecret;
      description = "Path to the raw OIDC client secret file.";
    };

    clientSecretHash = mkOption {
      type = types.path;
      default = oidcCfg.defaultClientSecretHash;
      description = "Path to the hashed OIDC client secret file for Authelia.";
    };
  };

  config = mkIf (cfg.enable && cfg.oidc.enable) {
    # Register the client in Authelia's OIDC provider
    hmStacks.authelia.oidc.clients.${cfg.oidc.clientID} = {
      client_id = cfg.oidc.clientID;
      client_name = "FRP Client (${stackCommon.systemName})";
      client_secret = mkDefault cfg.oidc.clientSecretHash;
      public = false;
      authorization_policy = mkDefault "one_factor";
      grant_types = ["client_credentials"];
      scopes = ["authelia.bearer.authz"];
      audience = optional (config.hmStacks.common.authUrl != null) config.hmStacks.common.authUrl;
      token_endpoint_auth_method = "client_secret_basic";
      access_token_signed_response_alg = "RS256";
    };

    virtualisation.quadlet.containers.${stack} = {
      stack-secrets = {
        "frpc_oidc_client_secret" = {
          source = cfg.oidc.clientSecret;
          type = "env";
          target = "FRPC_OIDC_CLIENT_SECRET";
        };
      };
    };
  };
}
