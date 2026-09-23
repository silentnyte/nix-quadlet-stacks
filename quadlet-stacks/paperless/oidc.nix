{
  config,
  lib,
  stackCommon,
  ...
}:
with lib; let
  stack = "paperless";
  cfg = config.hmStacks.${stack};
  appCfg = config.virtualisation.quadlet.containers."${stack}-ngx";
  oidcCfg = config.hmStacks.authelia.oidc;

  # Build the PAPERLESS_SOCIALACCOUNT_PROVIDERS JSON value (secret read at runtime from pod secret)
  socialAccountProviders = builtins.toJSON {
    openid_connect = {
      SCOPE = ["openid" "profile" "email"];
      OAUTH_PKCE_ENABLED = true;
      APPS = [
        {
          provider_id = "authelia";
          name = "Authelia";
          client_id = stack;
          # secret is injected at container start from PAPERLESS_OIDC_CLIENT_SECRET env var
          # which is set from the pod-mounted secret file via environmentFiles
          client_secret = "\${PAPERLESS_OIDC_CLIENT_SECRET}";
          settings = {
            server_url = stackCommon.authUrl;
            token_auth_method = "client_secret_basic";
          };
        }
      ];
    };
  };
in {
  options.hmStacks.${stack}.oidc = {
    enable = mkEnableOption ''
      OIDC login with Authelia for Paperless-ngx. Registers an OIDC client in Authelia
      and configures the allauth OIDC provider in Paperless-ngx.

      <https://www.authelia.com/integration/openid-connect/clients/paperless/>
      <https://docs.paperless-ngx.com/advanced_usage/#openid-connect-and-social-authentication>
    '';

    clientSecret = mkOption {
      type = types.path;
      default = config.hmStacks.authelia.oidc.defaultclientSecret;
      description = "Path to the file containing the raw OIDC client secret. Sets PAPERLESS_OIDC_CLIENT_SECRET.";
    };

    clientSecretHash = mkOption {
      type = types.path;
      default = config.hmStacks.authelia.oidc.defaultclientSecretHash;
      description = ''
        Path to the file containing the pre-hashed OIDC client secret for Authelia.
        Used by Authelia to verify the client secret.
        Generate with: authelia crypto hash generate pbkdf2 --no-confirm --password "$(cat secret-file)"
      '';
    };

    groups = {
      user = mkOption {
        type = types.str;
        default = "${stack}_user";
        description = "LLDAP group whose members are assigned the 'User' role";
      };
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
        authorization_policy = mkDefault "one_factor";
        require_pkce = true;
        pkce_challenge_method = "S256";
        pre_configured_consent_duration = mkDefault oidcCfg.defaultConsentDuration;
        redirect_uris = [
          "${appCfg.traefik-ext.url}/accounts/oidc/authelia/login/callback/"
        ];
      };
    };

    hmStacks.lldap.bootstrap.groups = mkIf config.hmStacks.lldap.enable {
      ${cfg.oidc.groups.user} = {};
    };

    virtualisation.quadlet = {
      containers."${stack}-ngx" = {
        containerConfig = {
          stack-secrets = {
            "oidc_client_secret" = {
              source = cfg.oidc.clientSecret;
              type = "env";
              target = "PAPERLESS_OIDC_CLIENT_SECRET";
            };
          };

          environments = {
            PAPERLESS_APPS = "allauth.socialaccount.providers.openid_connect";
            PAPERLESS_SOCIALACCOUNT_PROVIDERS = socialAccountProviders;
          };
        };

        authelia-ext.enable = mkDefault true;
      };
    };
  };
}
