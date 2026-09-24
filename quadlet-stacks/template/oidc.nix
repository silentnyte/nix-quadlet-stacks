{
  config,
  lib,
  stackCommon,
  ...
}:
with lib; let
  stack = "<stack-name>";
  cfg = config.hmStacks.${stack};
  appCfg = config.virtualisation.quadlet.containers.${stack};
  oidcCfg = config.hmStacks.authelia.oidc;
in {
  options.hmStacks.${stack}.oidc = {
    enable = mkEnableOption ''
      OIDC SSO registration with Authelia for this stack.

      <https://www.authelia.com/integration/<integration>/introduction/>
      <https://example.com/docs/oidc>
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
        client_name = stack;
        client_secret = mkDefault cfg.oidc.clientSecretHash;
        public = false;
        authorization_policy = mkDefault stack;
        require_pkce = true;
        pkce_challenge_method = "S256";
        pre_configured_consent_duration = mkDefault oidcCfg.defaultConsentDuration;
        redirect_uris = [
          "${appCfg.meta.externalUrl}/oauth/callback"
        ]; # Adjust path per app
        scopes = ["openid" "profile" "email" "groups"];
        response_types = ["code"];
        grant_types = ["authorization_code"];
        token_endpoint_auth_method = "client_secret_post";
        access_token_signed_response_alg = "RS256";
        userinfo_signed_response_alg = "none";
      };

      # OPTIONAL: Configure Authelia LDAP attribute mapping, claims policies, custom scopes, and authorization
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

    # Bootstrap LLDAP groups and custom user schema for OIDC role mapping
    hmStacks.lldap.bootstrap.groups = mkIf config.hmStacks.lldap.enable {
      ${cfg.oidc.groups.admin} = {};
      ${cfg.oidc.groups.user} = {};
    };

    virtualisation.quadlet.containers.${stack} = {
      # Mount the client secret into the container
      stack-secrets = {
        "oidc_client_secret" = {source = cfg.oidc.clientSecret;};
      };

      containerConfig = {
        environments = {
          # App-specific OIDC environment variables go here
          OIDC_CLIENT_ID = stack;
          OIDC_ISSUER_URL = stackCommon.authUrl;
          OIDC_SECRET_FILE = "/run/secrets/oidc_client_secret";
        };
      };
    };
  };
}
