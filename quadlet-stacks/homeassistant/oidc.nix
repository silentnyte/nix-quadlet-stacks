{
  config,
  lib,
  # pkgs,
  stackCommon,
  ...
}:
with lib; let
  stack = "homeassistant";
  cfg = config.hmStacks.${stack};
  appCfg = config.virtualisation.quadlet.containers.${stack};
  # configDir = "${stackCommon.stacksConfigDir}/${stack}";
  oidcCfg = config.hmStacks.authelia.oidc;
  isConfidential = cfg.oidc.clientSecret != null;
in {
  options.hmStacks.${stack} = {
    oidc = {
      enable = mkEnableOption ''
        OIDC SSO integration with Authelia for Home Assistant using hass-oidc-auth.

        <https://github.com/christiaangoossens/hass-oidc-auth>
        <https://www.authelia.com/integration/openid-connect/introduction/>
      '';

      clientSecret = mkOption {
        type = types.nullOr types.path;
        default = null;
        description = ''
          Path to the raw OIDC client secret file. If null (default), Home Assistant
          is configured as a public PKCE client as recommended by hass-oidc-auth.
        '';
      };

      clientSecretHash = mkOption {
        type = types.nullOr types.path;
        default = null;
        description = "Path to the hashed OIDC client secret file for Authelia (if using confidential client).";
      };

      displayName = mkOption {
        type = types.str;
        default = "Authelia";
        description = "Display name for the OIDC provider on the Home Assistant login page.";
      };

      defaultRedirect = mkOption {
        type = types.bool;
        default = true;
        description = "Whether to automatically redirect to the OIDC login page by default.";
      };

      groups = {
        admin = mkOption {
          type = types.str;
          default = "${stack}_admin";
          description = "LLDAP group whose members are assigned the 'Admin' role in Home Assistant.";
        };

        user = mkOption {
          type = types.str;
          default = "${stack}_user";
          description = "LLDAP group whose members are assigned the 'User' role in Home Assistant.";
        };
      };
    };

    customComponents.oidc = {
      enable = mkOption {
        type = types.bool;
        default = cfg.customComponents.oidc.version != null && cfg.customComponents.oidc.hash != null;
        description = "Whether to install hass-oidc-auth (enabled automatically when version and hash are set).";
      };

      version = mkOption {
        type = types.nullOr types.str;
        default = null;
        description = "hass-oidc-auth release version.";
      };

      hash = mkOption {
        type = types.nullOr types.str;
        default = null;
        description = "SRI hash for hass-oidc-auth release zip.";
      };
    };
  };

  config = mkIf (cfg.enable && cfg.oidc.enable) {
    assertions = [
      {
        assertion = cfg.oidc.enable -> (cfg.customComponents.oidc.version != null && cfg.customComponents.oidc.hash != null);
        message = "hmStacks.homeassistant: When `oidc.enable` is true, `customComponents.oidc.version` and `customComponents.oidc.hash` must be set for hass-oidc-auth.";
      }
    ];

    # Home Assistant auth_oidc integration configuration
    hmStacks.${stack}.settings.auth_oidc =
      {
        # provider = "authelia";
        client_id = stack;
        discovery_url = "${stackCommon.authUrl}/.well-known/openid-configuration";
        display_name = cfg.oidc.displayName;
        claims = {
          display_name = "name";
          groups = "groups";
          username = "preferred_username";
        };
        features = {
          automatic_person_creation = true;
          automatic_user_linking = false;
          include_groups_scope = true;
          default_redirect = cfg.oidc.defaultRedirect;
        };
        roles = {
          admin = cfg.oidc.groups.admin;
          user = cfg.oidc.groups.user;
        };
      }
      // optionalAttrs isConfidential {
        client_secret = "!env_var OIDC_CLIENT_SECRET";
      };

    # Register the OIDC client in Authelia
    hmStacks.authelia = {
      oidc.clients.${stack} = {
        client_id = stack;
        client_name = "Home Assistant";
        client_secret = mkIf isConfidential cfg.oidc.clientSecretHash;
        public = !isConfidential;
        authorization_policy = mkDefault stack;
        require_pkce = true;
        pkce_challenge_method = "S256";
        pre_configured_consent_duration = mkDefault oidcCfg.defaultConsentDuration;
        redirect_uris = [
          "${appCfg.meta.externalUrl}/auth/oidc/callback"
        ];
        scopes = ["openid" "profile" "email" "groups"];
        response_types = ["code"];
        grant_types = ["authorization_code"];
        token_endpoint_auth_method = mkDefault (
          if isConfidential
          then "client_secret_post"
          else "none"
        );
        # Disabled: Home Assistant does not validate the access token as a JWT, so the default opaque token is fine.
        # Re-enabling RS256 requires `audience` to be set (RFC9068 check, Authelia v4.39+).
        # access_token_signed_response_alg = "RS256";
        userinfo_signed_response_alg = "none";
      };

      settings = mkDefault {
        identity_providers.oidc.authorization_policies.${stack} = {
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

    # Bootstrap LLDAP groups for Home Assistant role mapping
    hmStacks.lldap.bootstrap.groups = mkIf config.hmStacks.lldap.enable {
      ${cfg.oidc.groups.admin} = {};
      ${cfg.oidc.groups.user} = {};
    };

    virtualisation.quadlet.containers.${stack} = {
      # If confidential client is configured, mount the secret
      stack-secrets = mkIf isConfidential {
        "oidc_client_secret" = {
          source = cfg.oidc.clientSecret;
          type = "env";
          target = "OIDC_CLIENT_SECRET";
        };
      };
    };
  };
}
