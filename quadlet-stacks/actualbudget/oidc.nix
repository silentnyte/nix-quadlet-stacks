{
  config,
  lib,
  stackCommon,
  ...
}:
with lib; let
  stack = "actualbudget";
  cfg = config.hmStacks.${stack};
  appCfg = config.virtualisation.quadlet.containers.${stack};
  oidcCfg = config.hmStacks.authelia.oidc;
in {
  options.hmStacks.${stack}.oidc = {
    enable = mkEnableOption ''
      OIDC SSO integration with Authelia for Actual Budget.

      <https://www.authelia.com/integration/openid-connect/clients/actual-budget/>
      <https://actualbudget.org/docs/config/oauth-auth/>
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

    userCreationMode = mkOption {
      type = types.enum ["login" "manual"];
      default = "login";
      description = ''
        User creation mode for OIDC logins.
        'login' automatically provisions an account on first login.
      '';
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
    # Register the client in Authelia's OIDC provider
    hmStacks.authelia = {
      oidc.clients.${stack} = {
        client_id = stack;
        client_name = "Actual Budget";
        client_secret = mkDefault cfg.oidc.clientSecretHash;
        public = false;
        authorization_policy = mkDefault stack;
        require_pkce = true;
        pkce_challenge_method = "S256";
        pre_configured_consent_duration = mkDefault oidcCfg.defaultConsentDuration;
        redirect_uris = [
          "${appCfg.meta.externalUrl}/openid/callback"
        ];
        scopes = ["openid" "profile" "groups" "email"];
        response_types = ["code"];
        grant_types = ["authorization_code"];
        token_endpoint_auth_method = "client_secret_basic";
        access_token_signed_response_alg = "none";
        userinfo_signed_response_alg = "none";
      };

      settings = mkDefault {
        identity_providers.oidc = {
          authorization_policies.${stack} = {
            default_policy = "deny";
            rules = [
              {
                policy = mkDefault oidcCfg.defaultAllowPolicy;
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

    # Bootstrap LLDAP groups for Actual Budget
    hmStacks.lldap.bootstrap.groups = mkIf config.hmStacks.lldap.enable {
      ${cfg.oidc.groups.admin} = {};
      ${cfg.oidc.groups.user} = {};
    };

    virtualisation.quadlet.containers.${stack} = {
      stack-secrets = {
        # FIXME(actualbudget): ACTUAL_OPENID_CLIENT_SECRET_FILE not working
        # "oidc_client_secret" = {source = cfg.oidc.clientSecret;};
        "oidc_client_secret" = {
          source = cfg.oidc.clientSecret;
          type = "env";
          target = "ACTUAL_OPENID_CLIENT_SECRET";
        };
      };

      containerConfig.environments = {
        ACTUAL_LOGIN_METHOD = "openid";
        ACTUAL_OPENID_DISCOVERY_URL = "${stackCommon.authUrl}/.well-known/openid-configuration";
        ACTUAL_OPENID_CLIENT_ID = stack;
        # ACTUAL_OPENID_CLIENT_SECRET_FILE = "/run/secrets/oidc_client_secret";
        ACTUAL_OPENID_SERVER_HOSTNAME = appCfg.meta.externalUrl;
        ACTUAL_OPENID_AUTH_METHOD = "oauth2";
        ACTUAL_USER_CREATION_MODE = cfg.oidc.userCreationMode;
      };
    };
  };
}
