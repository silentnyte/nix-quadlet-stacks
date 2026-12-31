{
  config,
  lib,
  stackCommon,
  ...
}:
with lib; let
  stack = "gatus";
  cfg = config.hmStacks.${stack};
  appCfg = config.virtualisation.quadlet.containers.${stack};
  oidcCfg = config.hmStacks.authelia.oidc;
  clientId = cfg.oidc.clientId;
  clientName =
    if clientId == stack
    then "Gatus"
    else "Gatus (${clientId})";
in {
  options.hmStacks.${stack}.oidc = {
    enable = mkEnableOption ''
      OIDC SSO integration with Authelia for Gatus.
      Registers an OIDC client in Authelia and configures `security.oidc` in Gatus.

      <https://www.authelia.com/integration/openid-connect/clients/gatus/>
      <https://gatus.io/docs/security>
    '';

    clientId = mkOption {
      type = types.str;
      default = stack;
      description = "OIDC client ID registered with Authelia (override per host when running multiple Gatus instances).";
    };

    clientSecret = mkOption {
      type = types.path;
      default = oidcCfg.defaultClientSecret;
      description = "Path to the raw OIDC client secret file (injected as OIDC_CLIENT_SECRET).";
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
    ];

    hmStacks.${stack}.settings = mkDefault {
      security.oidc = {
        issuer-url = stackCommon.authUrl;
        redirect-url = "${appCfg.meta.externalUrl}/authorization-code/callback";
        client-id = clientId;
        client-secret = "$OIDC_CLIENT_SECRET";
        scopes = ["openid" "profile" "email"];
      };
    };

    hmStacks.authelia = {
      oidc.clients.${clientId} = {
        client_id = clientId;
        client_name = clientName;
        client_secret = mkDefault cfg.oidc.clientSecretHash;
        public = false;
        authorization_policy = mkDefault clientId;
        # Gatus does not support PKCE
        require_pkce = false;
        pkce_challenge_method = "";
        pre_configured_consent_duration = mkDefault oidcCfg.defaultConsentDuration;
        redirect_uris = [
          "${appCfg.meta.externalUrl}/authorization-code/callback"
        ];
        scopes = ["openid" "profile" "email"];
        response_types = ["code"];
        grant_types = ["authorization_code"];
        token_endpoint_auth_method = "client_secret_basic";
        # Gatus does not validate access tokens as JWTs; opaque tokens avoid RFC 9068 audience checks
        access_token_signed_response_alg = "none";
        userinfo_signed_response_alg = "none";
      };

      settings = mkDefault {
        identity_providers.oidc = {
          # Gatus allowed-subjects only checks the sub claim, so group filtering is enforced here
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
        "oidc_client_secret" = {
          source = cfg.oidc.clientSecret;
          type = "env";
          target = "OIDC_CLIENT_SECRET";
        };
      };
    };
  };
}
