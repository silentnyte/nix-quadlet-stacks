{
  config,
  lib,
  stackCommon,
  ...
}:
with lib; let
  stack = "immich";
  stackMain = "${stack}-main";
  cfg = config.hmStacks.${stack};
  appCfg = config.virtualisation.quadlet.containers.${stackMain};
  oidcCfg = config.hmStacks.authelia.oidc;
in {
  options.hmStacks.${stack}.oidc = {
    enable = mkEnableOption ''
      OIDC login with Authelia for Immich. Registers an OIDC client in Authelia and
      configures the oauth block in Immich's config.json via gomplate runtime templating.
      The client secret is read from a file at container startup time, so it never
      appears in the Nix store.

      <https://www.authelia.com/integration/openid-connect/clients/immich/>
      <https://immich.app/docs/administration/oauth/>
    '';

    clientSecret = mkOption {
      type = types.path;
      default = config.hmStacks.authelia.oidc.defaultClientSecret;
      description = "Path to the file containing the raw OIDC client secret. Templated into config.json via gomplate (clientSecret).";
    };

    clientSecretHash = mkOption {
      type = types.path;
      default = config.hmStacks.authelia.oidc.defaultClientSecretHash;
      description = ''
        Path to the file containing the pre-hashed OIDC client secret for Authelia.
        Used by Authelia to verify the client secret.
        Generate with: authelia crypto hash generate pbkdf2 --no-confirm --password "$(cat secret-file)"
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

    autoRegister = mkOption {
      type = types.bool;
      default = true;
      description = "Automatically register new users on first OIDC login.";
    };

    autoLaunch = mkOption {
      type = types.bool;
      default = false;
      description = "Automatically redirect to OIDC login page.";
    };
  };

  config = mkIf (cfg.enable && !cfg.mlOnly && cfg.oidc.enable) {
    # Inject OIDC oauth settings into config.json template
    hmStacks.${stack} = {
      settings.oauth = {
        enabled = true;
        issuerUrl = stackCommon.authUrl;
        clientId = stack;
        # Using custom delimiters [[ ]] for gomplate; double-check that they are literal in the final JSON.
        clientSecret = "[[ file.Read `" + (toString cfg.oidc.clientSecret) + "` | strings.TrimSpace ]]";
        scope = "openid email profile ${stack}";
        buttonText = "Login with Authelia";
        autoRegister = cfg.oidc.autoRegister;
        autoLaunch = cfg.oidc.autoLaunch;
        # null = unlimited fallback when immich_quota claim is unset (0 blocks uploads in Immich)
        defaultStorageQuota = mkDefault null;
        mobileOverrideEnabled = false;
        mobileRedirectUri = "";
        storageLabelClaim = "preferred_username";
        storageQuotaClaim = "immich_quota";
        roleClaim = "immich_role";
        timeout = 30000;
        tokenEndpointAuthMethod = "client_secret_post";
      };
    };

    # Register OIDC client and configure claims/authorization in Authelia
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
          "${appCfg.meta.externalUrl}/auth/login"
          "${appCfg.meta.externalUrl}/user-settings"
          "app.immich:///oauth-callback"
        ];
        scopes = ["openid" "profile" "email" stack];
        response_types = ["code"];
        grant_types = ["authorization_code"];
        token_endpoint_auth_method = "client_secret_post";
        access_token_signed_response_alg = "none";
        userinfo_signed_response_alg = "none";
        claims_policy = stack;
      };

      # Configure Authelia LDAP attribute mapping, claims policies, custom scopes, and authorization for Immich
      settings = mkDefault {
        # Map the immich-quota LDAP attribute so Authelia can include it in OIDC tokens
        authentication_backend.ldap.attributes.extra = {
          immich-quota = {
            name = "immich_quota";
            value_type = "integer";
          };
        };

        identity_providers.oidc = {
          claims_policies.${stack} = {
            id_token = ["email" "name" "groups" "preferred_username"];
            custom_claims = {
              immich_quota.attribute = "immich_quota";
              immich_role.attribute = "immich_role";
            };
          };
          scopes.${stack}.claims = ["immich_quota" "immich_role"];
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
        definitions.user_attributes."immich_role".expression = ''"${cfg.oidc.groups.admin}" in groups ? "admin" : "user"'';
      };
    };

    # Bootstrap LLDAP groups and custom user schema for OIDC role mapping
    hmStacks.lldap.bootstrap = mkIf config.hmStacks.lldap.enable {
      groups = {
        ${cfg.oidc.groups.admin} = {};
        ${cfg.oidc.groups.user} = {};
      };
      userSchemas = {
        immich-quota.attributeType = "INTEGER";
      };
    };
  };
}
