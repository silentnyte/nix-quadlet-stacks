{
  config,
  lib,
  stackCommon,
  ...
}:
with lib; let
  stack = "dynacat";
  cfg = config.hmStacks.${stack};
  appCfg = config.virtualisation.quadlet.containers.${stack};
  oidcCfg = config.hmStacks.authelia.oidc;
in {
  options.hmStacks.${stack}.oidc = {
    enable = mkEnableOption ''
      OIDC SSO integration with Authelia for Dynacat.

      <https://dynacat.artur.zone/#authentication/authelia>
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

    disablePassword = mkOption {
      type = types.bool;
      default = true;
      description = "Disable password authentication and enforce OIDC-only login.";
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
    # Configure Dynacat's OIDC authentication in dynacat.yml
    hmStacks.${stack}.settings = {
      auth = {
        secret-key = "\${AUTH_SECRET}";
        disable-password = cfg.oidc.disablePassword;
        oidc = {
          issuer-url = stackCommon.authUrl;
          client-id = stack;
          client-secret = "\${secret:oidc_client_secret}";
          redirect-url = "${appCfg.meta.externalUrl}/api/oidc/callback";
          scopes = ["openid" "profile" "email" "groups"];
          username-claim = "preferred_username";
          groups-claim = "groups";
          allowed-groups = [
            cfg.oidc.groups.admin
            cfg.oidc.groups.user
          ];
        };
      };
      server = {
        editing-groups = [
          cfg.oidc.groups.admin
        ];
      };
    };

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
          "${appCfg.meta.externalUrl}/api/oidc/callback"
        ];
        scopes = ["openid" "profile" "email" "groups"];
        response_types = ["code"];
        grant_types = ["authorization_code"];
        token_endpoint_auth_method = "client_secret_basic";
        userinfo_signed_response_alg = "none";
        claims_policy = stack;
      };

      settings = mkDefault {
        identity_providers.oidc = {
          claims_policies.${stack}.id_token = [
            "email"
            "name"
            "groups"
            "preferred_username"
          ];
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

    # Bootstrap LLDAP groups for OIDC role mapping
    hmStacks.lldap.bootstrap.groups = mkIf config.hmStacks.lldap.enable {
      ${cfg.oidc.groups.admin} = {};
      ${cfg.oidc.groups.user} = {};
    };

    virtualisation.quadlet.containers.${stack} = {
      stack-secrets = {
        "oidc_client_secret" = {source = cfg.oidc.clientSecret;};
      };
    };
  };
}
