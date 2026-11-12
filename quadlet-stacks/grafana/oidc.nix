{
  config,
  lib,
  pkgs,
  stackCommon,
  ...
}:
with lib; let
  stack = "grafana";
  cfg = config.hmStacks.${stack};
  appCfg = config.virtualisation.quadlet.containers.${stack};
  configDir = "${stackCommon.stacksConfigDir}/${stack}";
  oidcCfg = config.hmStacks.authelia.oidc;
in {
  options.hmStacks.${stack}.oidc = {
    enable = mkEnableOption ''
      OIDC login with Authelia via Generic OAuth.
      Registers an OIDC client in Authelia and configures GF_AUTH_GENERIC_OAUTH_* env vars.

      <https://www.authelia.com/integration/openid-connect/clients/grafana/>
      <https://grafana.com/docs/grafana/latest/setup-grafana/configure-security/configure-authentication/generic-oauth/>
    '';

    clientSecret = mkOption {
      type = types.path;
      default = config.hmStacks.authelia.oidc.defaultclientSecret;
      description = "Path to the file containing the raw OIDC client secret. Sets GF_AUTH_GENERIC_OAUTH_CLIENT_SECRET.";
    };

    clientSecretHash = mkOption {
      type = types.path;
      default = config.hmStacks.authelia.oidc.defaultclientSecretHash;
      description = "Path to the file containing the pre-hashed OIDC client secret. Used by Authelia to verify the client secret.";
    };

    groups = {
      # TODO(gafana): How to allow admin user to use authelia
      admin = mkOption {
        type = types.str;
        default = "${stack}_admin";
        description = "LLDAP group whose members are assigned the 'Admin' role";
      };

      editor = mkOption {
        type = types.str;
        default = "${stack}_editor";
        description = "LLDAP group whose members are assigned the 'Editor' role";
      };

      viewer = mkOption {
        type = types.str;
        default = "${stack}_viewer";
        description = "LLDAP group whose members are assigned the 'Viewer' role";
      };
    };

    settingsRoleAttributeFile = mkOption {
      type = types.path;
      description = "Path to the JMESPath expression file for role mapping.";
    };
  };

  config = mkIf (cfg.enable && cfg.oidc.enable) {
    # Register OIDC client in Authelia when OIDC is enabled
    hmStacks.authelia = {
      oidc.clients.${stack} = {
        client_id = stack;
        client_name = stack;
        client_secret = mkDefault cfg.oidc.clientSecretHash;
        public = false;
        authorization_policy = mkDefault "two_factor";
        require_pkce = true;
        pkce_challenge_method = "S256";
        pre_configured_consent_duration = mkDefault oidcCfg.defaultConsentDuration;
        redirect_uris = [
          "${appCfg.meta.externalUrl}/login/generic_oauth"
        ];
        scopes = ["openid" "profile" "email" "groups"];
        response_types = ["code"];
        grant_types = ["authorization_code"];
        # Disabled: Grafana does not validate the access token as a JWT, so the default opaque token is fine.
        # Re-enabling RS256 requires `audience` to be set (RFC9068 check, Authelia v4.39+).
        access_token_signed_response_alg = "none";
        userinfo_signed_response_alg = "none";
        token_endpoint_auth_method = "client_secret_basic";
        claims_policy = stack;
      };

      # Explicitly request groups/email/name/preferred_username in the ID token.
      # Since Authelia 4.39+ these claims are NOT included by default.
      # <https://www.authelia.com/integration/openid-connect/openid-connect-1.0-claims/#restore-functionality-prior-to-claims-parameter>
      settings = mkDefault {
        identity_providers.oidc.claims_policies.${stack}.id_token = [
          "email"
          "name"
          "groups"
          "preferred_username"
        ];
      };
    };

    hmStacks.${stack}.oidc.settingsRoleAttributeFile = mkDefault (pkgs.writeText "grafana-role-attribute-path" "contains(groups[*], '${cfg.oidc.groups.admin}') && 'Admin' || contains(groups[*], '${cfg.oidc.groups.editor}') && 'Editor' || contains(groups[*], '${cfg.oidc.groups.viewer}') && 'Viewer' || 'None'");

    hmStacks.lldap.bootstrap.groups = mkIf config.hmStacks.lldap.enable {
      ${cfg.oidc.groups.admin} = {};
      ${cfg.oidc.groups.editor} = {};
      ${cfg.oidc.groups.viewer} = {};
    };

    virtualisation.quadlet.containers.${stack} = {
      stack-files = [
        "${cfg.oidc.settingsRoleAttributeFile}:${configDir}/oidc/role_attribute_path"
      ];

      stack-secrets = {
        "oidc_client_secret" = {source = cfg.oidc.clientSecret;};
      };

      containerConfig = {
        environments = {
          GF_SERVER_ROOT_URL = appCfg.meta.externalUrl;
          GF_AUTH_GENERIC_OAUTH_ENABLED = "true";
          GF_AUTH_GENERIC_OAUTH_NAME = "Authelia";
          GF_AUTH_GENERIC_OAUTH_ICON = "signin";
          GF_AUTH_GENERIC_OAUTH_CLIENT_ID = stack;
          GF_AUTH_GENERIC_OAUTH_CLIENT_SECRET = "$__file{/run/secrets/oidc_client_secret}";
          GF_AUTH_GENERIC_OAUTH_SCOPES = "openid,profile,email,groups";
          GF_AUTH_GENERIC_OAUTH_EMPTY_SCOPES = "false";
          GF_AUTH_GENERIC_OAUTH_AUTH_URL = "${stackCommon.authUrl}/api/oidc/authorization";
          # Use internal network for backend API calls to avoid hairpin NAT / firewall issues
          GF_AUTH_GENERIC_OAUTH_TOKEN_URL = "${stackCommon.authUrl}/api/oidc/token";
          GF_AUTH_GENERIC_OAUTH_API_URL = "${stackCommon.authUrl}/api/oidc/userinfo";
          GF_AUTH_GENERIC_OAUTH_LOGIN_ATTRIBUTE_PATH = "preferred_username";
          GF_AUTH_GENERIC_OAUTH_GROUPS_ATTRIBUTE_PATH = "groups";
          GF_AUTH_GENERIC_OAUTH_NAME_ATTRIBUTE_PATH = "name";
          GF_AUTH_GENERIC_OAUTH_USE_PKCE = "true";
          GF_AUTH_GENERIC_OAUTH_ROLE_ATTRIBUTE_PATH = "$__file{/etc/grafana/oidc/role_attribute_path}";
          GF_AUTH_GENERIC_OAUTH_AUTH_STYLE = "InHeader";

          GF_AUTH_GENERIC_OAUTH_EMAIL_ATTRIBUTE_NAME = "email";
          GF_AUTH_GENERIC_OAUTH_ALLOW_ASSIGN_GRAFANA_ADMIN = "true";
          GF_AUTH_GENERIC_OAUTH_ALLOW_ASSIGN_ORGANIZATION_ROLES = "true";
        };
      };
    };
  };
}
