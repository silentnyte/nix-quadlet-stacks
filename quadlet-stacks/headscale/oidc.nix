{
  config,
  lib,
  ...
}:
with lib; let
  stack = "headscale";
  cfg = config.hmStacks.${stack};
  appCfg = config.virtualisation.quadlet.containers.${stack};
  oidcCfg = config.hmStacks.authelia.oidc;
  inherit (appCfg) meta;
in {
  options.hmStacks.${stack}.oidc = {
    enable = mkEnableOption ''
      OIDC authentication for Headscale via Authelia.
      Allows users to log in with LLDAP credentials and multi-factor authentication.

      <https://www.authelia.com/integration/openid-connect/clients/headscale/>
      <https://headscale.net/stable/ref/oidc/>
    '';

    clientSecret = mkOption {
      type = types.path;
      default = oidcCfg.defaultclientSecret;
      description = "Path to the raw OIDC client secret file.";
    };

    clientSecretHash = mkOption {
      type = types.path;
      default = oidcCfg.defaultclientSecretHash;
      description = "Path to the hashed OIDC client secret file (used by Authelia).";
    };

    groups = {
      user = mkOption {
        type = types.nullOr types.str;
        default = "${stack}_user";
        description = "LLDAP group whose members are assigned the 'User' role";
      };
    };

    onlyStartIfOidcIsAvailable = mkOption {
      type = types.bool;
      default = false;
      description = "Whether Headscale must strictly require OIDC readiness before starting. When true, systemd waits for Authelia to become reachable.";
    };
  };

  config = mkIf (cfg.enable && cfg.oidc.enable) {
    virtualisation.quadlet.containers.${stack} = {
      stack-secrets = {
        "headscale_oidc_client_secret" = {
          source = cfg.oidc.clientSecret;
        };
      };

      unitConfig = mkIf cfg.oidc.onlyStartIfOidcIsAvailable {
        Wants = ["wait-for-auth.service"];
        After = ["wait-for-auth.service"];
      };
    };

    hmStacks.authelia = {
      oidc.clients.${stack} = {
        client_id = stack;
        client_name = meta.displayName;
        client_secret = mkDefault cfg.oidc.clientSecretHash;
        public = false;
        authorization_policy = mkDefault "two_factor";
        require_pkce = true;
        pkce_challenge_method = "S256";
        response_types = ["code"];
        grant_types = ["authorization_code"];
        token_endpoint_auth_method = "client_secret_basic";
        pre_configured_consent_duration = mkDefault oidcCfg.defaultConsentDuration;
        redirect_uris = [
          "${appCfg.meta.externalUrl}/oidc/callback"
        ];
        scopes = ["openid" "profile" "email"] ++ optional (cfg.oidc.groups.user != null) "groups";
        access_token_signed_response_alg = "none";
        userinfo_signed_response_alg = "none";
        claims_policy = stack;
      };

      settings = mkDefault {
        identity_providers.oidc.claims_policies.${stack}.id_token =
          [
            "email"
            "name"
            "preferred_username"
          ]
          ++ optional (cfg.oidc.groups.user != null) "groups";
      };
    };

    # Bootstrap LLDAP group for Headscale users if LLDAP is enabled on this host
    hmStacks.lldap.bootstrap.groups = mkIf (config.hmStacks.lldap.enable && cfg.oidc.groups.user != null) {
      ${cfg.oidc.groups.user} = {};
    };
  };
}
