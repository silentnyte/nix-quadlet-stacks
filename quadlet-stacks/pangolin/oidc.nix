# Pangolin UI settings
#
# Client ID: ${stack}
# Client Secret: cfg.oidc.clientSecret
# Authorization URL: ${stackCommon.authUrl}/api/oidc/authorization
# Token URL: ${stackCommon.authUrl}/api/oidc/token
#
# Token Configuration
# Scopes: openid profile email groups
#
# Auto Provision Settings > Organization Policy
# Raw Expression: [contains(groups || `[]`, 'pangolin_admin') && ['Admin'] || contains(groups || `[]`, 'pangolin_users') && ['Member'] || ['Member']][]
{
  config,
  lib,
  ...
}:
with lib; let
  stack = "pangolin";
  stackMain = "${stack}-main";
  cfg = config.hmStacks.${stack};
  appCfg = config.virtualisation.quadlet.containers.${stackMain};
  oidcCfg = config.hmStacks.authelia.oidc;
in {
  options.hmStacks.${stack}.oidc = {
    enable = mkEnableOption ''
      OIDC login with Authelia for Pangolin. Registers an OIDC client in Authelia.
      The configuration must be completed inside the Pangolin Admin UI Dashboard under
      Server Admin -> Identity Providers by choosing OAuth2/OIDC and entering the client credentials.

      <https://www.authelia.com/integration/openid-connect/clients/pangolin/>
      <https://docs.pangolin.net/manage/identity-providers/openid-connect>
    '';

    clientSecret = mkOption {
      type = types.path;
      default = oidcCfg.defaultClientSecret;
      description = "Path to the raw OIDC client secret file.";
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
        client_name = stack;
        client_secret = mkDefault cfg.oidc.clientSecretHash;
        public = false;
        authorization_policy = mkDefault "two_factor";
        require_pkce = true;
        pkce_challenge_method = "S256";
        pre_configured_consent_duration = mkDefault oidcCfg.defaultConsentDuration;
        redirect_uris = [
          "${appCfg.meta.externalUrl}/auth/idp/1/oidc/callback"
        ];
        scopes = ["openid" "profile" "email" "groups"];
        response_types = ["code"];
        grant_types = ["authorization_code"];
        access_token_signed_response_alg = "none";
        userinfo_signed_response_alg = "none";
        token_endpoint_auth_method = "client_secret_basic";
        claims_policy = stack;
      };

      settings = mkDefault {
        identity_providers.oidc.claims_policies.${stack}.id_token = [
          "email"
          "name"
          "groups"
          "preferred_username"
        ];
      };
    };

    # Bootstrap LLDAP groups and custom user schema for OIDC role mapping
    hmStacks.lldap.bootstrap.groups = mkIf config.hmStacks.lldap.enable {
      ${cfg.oidc.groups.admin} = {};
      ${cfg.oidc.groups.user} = {};
    };
  };
}
