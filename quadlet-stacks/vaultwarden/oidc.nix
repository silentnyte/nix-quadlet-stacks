{
  config,
  lib,
  stackCommon,
  ...
}:
with lib; let
  stack = "vaultwarden";
  cfg = config.hmStacks.${stack};
  appCfg = config.virtualisation.quadlet.containers.${stack};
in {
  options.hmStacks.${stack}.oidc = {
    enable = mkEnableOption ''
      OIDC login with Authelia for Vaultwarden. This will register an OIDC client in Authelia
      and setup the necessary configuration.

      For details, see:
      - <https://www.authelia.com/integration/openid-connect/clients/vaultwarden/>
      - <https://github.com/dani-garcia/vaultwarden/wiki/Enabling-SSO-support-using-OpenId-Connect>
    '';

    clientSecret = mkOption {
      type = types.path;
      description = "Path to file containing the OIDC client secret";
    };

    clientSecretHash = mkOption {
      type = types.path;
      description = "Path to file containing the pre-hashed OIDC client secret";
    };

    groups = {
      user = mkOption {
        type = types.str;
        default = "${stack}_user";
        description = "Users of this group will be able to log in";
      };
    };
  };

  config = mkIf (cfg.enable && cfg.oidc.enable) {
    hmStacks.authelia = {
      oidc.clients.${stack} = {
        client_id = stack;
        client_name = stack;
        client_secret = mkDefault cfg.oidc.clientSecretHash;
        public = false;
        authorization_policy = mkDefault "two_factor";
        require_pkce = true;
        pkce_challenge_method = "S256";
        pre_configured_consent_duration = "1 month";
        redirect_uris = [
          "${appCfg.meta.externalUrl}/identity/connect/oidc-signin"
        ];
      };

      # Configure Authelia LDAP attribute mapping, claims policies, custom scopes, and authorization for Vaultwarden
      settings = mkDefault {
        identity_providers.oidc = {
          authorization_policies.${stack} = {
            default_policy = "deny";
            rules = [
              {
                policy = mkDefault "two_factor";
                subject = [
                  "group:${cfg.oidc.groups.user}"
                ];
              }
            ];
          };
        };
      };
    };

    # Bootstrap LLDAP groups and custom user schema for OIDC role mapping
    hmStacks.lldap.bootstrap.groups = mkIf config.hmStacks.lldap.enable {
      ${cfg.oidc.groups.user} = {};
    };

    virtualisation.quadlet.containers.${stack} = {
      stack-secrets = {
        "sso_client_secret" = {source = cfg.oidc.clientSecret;};
      };

      containerConfig.environments = {
        SSO_ENABLED = "true";
        # SSO_ONLY = "true";
        SSO_SIGNUPS_MATCH_EMAIL = "true";
        SSO_ALLOW_UNKNOWN_EMAIL_VERIFICATION = "false";
        SSO_AUTHORITY = stackCommon.authUrl;
        SSO_PKCE = "true";
        SSO_CLIENT_ID = stack;
        SSO_CLIENT_SECRET_FILE = "/run/secrets/sso_client_secret";
      };
    };
  };
}
