{
  config,
  lib,
  pkgs,
  stackCommon,
  ...
}:
with lib; let
  stack = "forgejo";
  stackMain = "${stack}-main";
  cfg = config.hmStacks.${stack};
  appCfg = config.virtualisation.quadlet.containers.${stackMain};
  oidcCfg = config.hmStacks.authelia.oidc;

  oidcProviderName = "Authelia";
  provisionOidcScript = pkgs.callPackage ./provision-oidc.nix {
    inherit cfg stack stackMain stackCommon oidcProviderName;
  };
in {
  options.hmStacks.${stack}.oidc = {
    enable = mkEnableOption ''
      OIDC integration with Authelia for Forgejo.

      <https://www.authelia.com/integration/openid-connect/clients/forgejo/>
      <https://forgejo.org/docs/next/user/actions/security-openid-connect/>
    '';

    clientSecret = mkOption {
      type = types.path;
      default = oidcCfg.defaultClientSecret;
      description = "Path to the raw OIDC client secret file.";
    };

    clientSecretHash = mkOption {
      type = types.path;
      default = oidcCfg.defaultClientSecretHash;
      description = "Path to the hashed OIDC client secret file.";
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
        authorization_policy = mkDefault stack;
        require_pkce = true;
        pkce_challenge_method = "S256";
        consent_mode = "implicit";
        pre_configured_consent_duration = mkDefault oidcCfg.defaultConsentDuration;
        redirect_uris = [
          "${appCfg.meta.externalUrl}/user/oauth2/${oidcProviderName}/callback"
        ];
        scopes = ["openid" "profile" "email" "groups" "sshpubkey"];
        response_types = ["code"];
        grant_types = ["authorization_code"];
        access_token_signed_response_alg = "none";
        userinfo_signed_response_alg = "none";
        token_endpoint_auth_method = "client_secret_basic";
        claims_policy = mkDefault "sshpubkey";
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

    hmStacks.lldap.bootstrap.groups = mkIf config.hmStacks.lldap.enable {
      ${cfg.oidc.groups.user} = {};
      ${cfg.oidc.groups.admin} = {};
    };

    virtualisation.quadlet.containers.${stackMain} = {
      serviceConfig.ExecStartPost = [
        (getExe provisionOidcScript)
      ];

      stack-secrets."oidc_client_secret" = {source = cfg.oidc.clientSecret;};
    };
  };
}
