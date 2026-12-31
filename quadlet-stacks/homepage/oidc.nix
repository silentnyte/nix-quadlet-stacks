{
  config,
  lib,
  stackCommon,
  ...
}:
with lib; let
  stack = "homepage";
  cfg = config.hmStacks.${stack};
  appCfg = config.virtualisation.quadlet.containers.${stack};
  oidcCfg = config.hmStacks.authelia.oidc;
  clientId = cfg.oidc.clientId;
  clientName =
    if clientId == stack
    then "Homepage"
    else "Homepage (${clientId})";
in {
  options.hmStacks.${stack}.oidc = {
    enable = mkEnableOption ''
      OIDC SSO integration with Authelia for Homepage.
      Registers an OIDC client in Authelia and configures Homepage v2 built-in OIDC authentication.

      <https://www.authelia.com/integration/openid-connect/introduction/>
      <https://gethomepage.dev/configs/authentication/>
    '';

    clientId = mkOption {
      type = types.str;
      default = stack;
      description = "OIDC client ID registered with Authelia (override per host when running multiple Homepage instances).";
    };

    authSecret = mkOption {
      type = types.nullOr types.path;
      default = null;
      example = literalExpression ''config.sops.secrets."homepage/auth_secret".path'';
      description = "Path to the secret key file used to sign and encrypt session cookies (HOMEPAGE_AUTH_SECRET, at least 32 characters).";
    };

    clientSecret = mkOption {
      type = types.path;
      default = oidcCfg.defaultClientSecret;
      description = "Path to the raw OIDC client secret file (injected as HOMEPAGE_OIDC_CLIENT_SECRET).";
    };

    clientSecretHash = mkOption {
      type = types.path;
      default = oidcCfg.defaultClientSecretHash;
      description = "Path to the hashed OIDC client secret file (used by Authelia).";
    };

    groups = {
      admin = mkOption {
        type = types.str;
        default = "${stack}_admin";
        description = "LLDAP group whose members are allowed administrative access.";
      };

      user = mkOption {
        type = types.str;
        default = "${stack}_user";
        description = "LLDAP group whose members are allowed standard access.";
      };
    };
  };

  config = mkIf (cfg.enable && cfg.oidc.enable) {
    assertions = [
      {
        assertion = stackCommon.authUrl != null;
        message = "hmStacks.${stack}.oidc.enable requires hmStacks.common.authUrl to be set (or Authelia enabled on this host).";
      }
      {
        assertion = cfg.oidc.authSecret != null;
        message = "hmStacks.${stack}.oidc.enable requires hmStacks.${stack}.oidc.authSecret to be set.";
      }
    ];

    hmStacks.authelia = {
      oidc.clients.${clientId} = {
        client_id = clientId;
        client_name = clientName;
        client_secret = mkDefault cfg.oidc.clientSecretHash;
        public = false;
        authorization_policy = mkDefault clientId;
        require_pkce = true;
        pkce_challenge_method = "S256";
        pre_configured_consent_duration = mkDefault oidcCfg.defaultConsentDuration;
        redirect_uris = [
          "${appCfg.meta.externalUrl}/api/auth/callback/homepage-oidc"
        ];
        scopes = ["openid" "profile" "email"];
        response_types = ["code"];
        grant_types = ["authorization_code"];
        token_endpoint_auth_method = "client_secret_basic";
        # Homepage does not validate access tokens as JWTs; opaque tokens avoid RFC 9068 audience checks
        access_token_signed_response_alg = "none";
        userinfo_signed_response_alg = "none";
      };

      settings = mkDefault {
        identity_providers.oidc = {
          # Homepage delegates user/group authorization to the upstream OIDC provider
          authorization_policies.${clientId} = {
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

    hmStacks.lldap.bootstrap.groups = mkIf config.hmStacks.lldap.enable {
      ${cfg.oidc.groups.admin} = {};
      ${cfg.oidc.groups.user} = {};
    };

    virtualisation.quadlet.containers.${stack} = {
      stack-secrets = {
        "auth_secret" = {
          source = cfg.oidc.authSecret;
          type = "env";
          target = "HOMEPAGE_AUTH_SECRET";
        };
        "oidc_client_secret" = {
          source = cfg.oidc.clientSecret;
          type = "env";
          target = "HOMEPAGE_OIDC_CLIENT_SECRET";
        };
      };

      containerConfig.environments = {
        HOMEPAGE_AUTH_ENABLED = "true";
        HOMEPAGE_EXTERNAL_URL = appCfg.meta.externalUrl;
        HOMEPAGE_OIDC_ISSUER = stackCommon.authUrl;
        HOMEPAGE_OIDC_CLIENT_ID = clientId;
        HOMEPAGE_OIDC_NAME = mkDefault "Authelia";
        HOMEPAGE_OIDC_SCOPE = mkDefault "openid profile email";
        HOMEPAGE_OIDC_AUTO_LOGIN = mkDefault "true";
      };
    };
  };
}
