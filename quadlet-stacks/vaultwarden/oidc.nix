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
  oidcCfg = config.hmStacks.authelia.oidc;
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
      admin = mkOption {
        type = types.str;
        default = "${stack}_admin";
        description = "LLDAP group whose members are assigned the 'Admin' role";
      };

      user = mkOption {
        type = types.str;
        default = "${stack}_user";
        description = "LLDAP group whose members are assigned the 'User' role";
      };
    };
  };

  config = mkIf (cfg.enable && cfg.oidc.enable) {
    hmStacks.authelia = {
      oidc.clients.${stack} = {
        client_id = stack;
        client_name = "Vaultwarden";
        client_secret = mkDefault cfg.oidc.clientSecretHash;
        public = false;
        authorization_policy = mkDefault "two_factor";
        require_pkce = true;
        pkce_challenge_method = "S256";
        pre_configured_consent_duration = mkDefault oidcCfg.defaultConsentDuration;
        redirect_uris = [
          "${appCfg.meta.externalUrl}/identity/connect/oidc-signin"
        ];
        scopes = [
          "openid"
          "offline_access"
          "profile"
          "email"
          stack
        ];
        response_types = ["code"];
        grant_types = [
          "authorization_code"
          "refresh_token"
        ];
        access_token_signed_response_alg = "none";
        userinfo_signed_response_alg = "none";
        token_endpoint_auth_method = "client_secret_basic";
        claims_policy = stack;
      };

      # Configure Authelia LDAP attribute mapping, claims policies, custom scopes, and authorization for Vaultwarden
      settings = mkDefault {
        definitions.user_attributes."${stack}_roles".expression = ''"${cfg.oidc.groups.admin}" in groups ? ["admin"] : "${cfg.oidc.groups.user}" in groups ? ["user"] : [""]'';

        identity_providers.oidc = {
          claims_policies.${stack} = {
            id_token = ["email" "name" "groups" "preferred_username" "${stack}_roles"];
            custom_claims = {
              "${stack}_roles" = {};
            };
          };
          scopes.${stack}.claims = ["${stack}_roles"];

          authorization_policies.${stack} = {
            default_policy = "deny";
            rules = [
              {
                policy = mkDefault "two_factor";
                subject = [
                  "group:${cfg.oidc.groups.admin}"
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
      ${cfg.oidc.groups.admin} = {};
      ${cfg.oidc.groups.user} = {};
    };

    virtualisation.quadlet.containers.${stack} = {
      stack-secrets = {
        "sso_client_secret" = {source = cfg.oidc.clientSecret;};
      };

      containerConfig.environments = {
        SSO_ENABLED = "true";
        SSO_ONLY = "false";
        SSO_AUTHORITY = stackCommon.authUrl;
        SSO_SCOPES = "profile email offline_access ${stack}";
        SSO_PKCE = "true";
        SSO_CLIENT_ID = stack;
        SSO_CLIENT_SECRET_FILE = "/run/secrets/sso_client_secret";
        SSO_ROLES_ENABLED = "true";
        SSO_ROLES_DEFAULT_TO_USER = "true";
        SSO_ROLES_TOKEN_PATH = "/${stack}_roles";
        SSO_SIGNUPS_MATCH_EMAIL = "true";
        SSO_ALLOW_UNKNOWN_EMAIL_VERIFICATION = "false";
      };
    };
  };
}
