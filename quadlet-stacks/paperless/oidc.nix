{
  config,
  lib,
  pkgs,
  stackCommon,
  hmUser,
  ...
}:
with lib; let
  stack = "paperless";
  cfg = config.hmStacks.${stack};
  appCfg = config.virtualisation.quadlet.containers."${stack}-main";
  oidcCfg = config.hmStacks.authelia.oidc;

  json = pkgs.formats.json {};
  utils = pkgs.callPackage ../../lib {inherit config;};

  runtimeOidcConfigPath = "/run/user/${toString hmUser.uid}/${stack}/socialaccount_providers.json";

  providersTemplate = json.generate "paperless-socialaccount-template.json" {
    openid_connect = {
      SCOPE = ["openid" "profile" "email" "groups"];
      OAUTH_PKCE_ENABLED = true;
      APPS = [
        {
          provider_id = "authelia";
          name = "Authelia";
          client_id = stack;
          secret = ''{{ file.Read `${cfg.oidc.clientSecret}` | strings.TrimSpace }}'';
          settings = {
            server_url = stackCommon.authUrl;
            token_auth_method = "client_secret_basic";
          };
        }
      ];
    };
  };

  provisionOidcScript = utils.mkGomplateScript {
    name = "${stack}-oidc-config";
    templateFile = providersTemplate;
    runtimeConfigPath = runtimeOidcConfigPath;
    trimTrailingNewline = true;
  };
in {
  options.hmStacks.${stack}.oidc = {
    enable = mkEnableOption ''
      OIDC login with Authelia for Paperless-ngx. Registers an OIDC client in Authelia
      and configures the allauth OIDC provider in Paperless-ngx.

      For details, see:
      - <https://www.authelia.com/integration/openid-connect/clients/paperless/>
      - <https://docs.paperless-ngx.com/advanced_usage/#openid-connect-and-social-authentication>
    '';

    clientSecret = mkOption {
      type = types.path;
      default = config.hmStacks.authelia.oidc.defaultclientSecret;
      description = "Path to the file containing the raw OIDC client secret.";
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
      admin = mkOption {
        type = types.str;
        default = "${stack}_admin";
        description = "LLDAP group whose members are assigned the 'Admin' role";
      };

      user = mkOption {
        type = types.str;
        default = "${stack}_user";
        description = ''
          LLDAP group whose members are assigned the standard 'User' role in Paperless.

          NOTE: On a fresh deployment, Paperless does not create user groups in Django by default.
          To allow non-admin SSO users in this group to access the UI without a 403 Forbidden error:
          1. Log into Paperless as an administrator (using the local admin credentials or an account in `groups.admin`).
          2. Navigate to: Manage -> Users & Groups -> Groups -> Add Group.
          3. Set the Name to match this option (default: `paperless_user`).
          4. Assign the standard user permissions:
             - documents: Can view/add/change/delete document
             - documents: Can view/add/change/delete tag, correspondent, document type, storage path
             - documents: Can view/add/change/delete saved view & filter rule
             - documents: Can view/add/change ui settings (REQUIRED for the web UI to load)
          5. Save the group. Incoming SSO users in `paperless_user` will now automatically sync to this group
             and inherit its permissions upon login.
        '';
      };
    };
  };

  config = mkIf (cfg.enable && cfg.oidc.enable) {
    # Register OIDC client in Authelia when OIDC is enabled
    hmStacks.authelia = {
      oidc.clients.${stack} = {
        client_id = stack;
        client_name = "Paperless";
        client_secret = mkDefault cfg.oidc.clientSecretHash;
        public = false;
        authorization_policy = mkDefault stack;
        require_pkce = true;
        pkce_challenge_method = "S256";
        pre_configured_consent_duration = mkDefault oidcCfg.defaultConsentDuration;
        redirect_uris = [
          "${appCfg.meta.externalUrl}/accounts/oidc/authelia/login/callback/"
        ];
        scopes = ["openid" "profile" "email" "groups"];
        response_types = ["code"];
        grant_types = ["authorization_code"];
        access_token_signed_response_alg = "none";
        userinfo_signed_response_alg = "none";
        token_endpoint_auth_method = "client_secret_basic";
      };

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

    hmStacks.lldap.bootstrap.groups = mkIf config.hmStacks.lldap.enable {
      ${cfg.oidc.groups.admin} = {};
      ${cfg.oidc.groups.user} = {};
    };

    virtualisation.quadlet.containers."${stack}-main" = {
      unitConfig = {
        Wants = ["wait-for-auth.service"];
        After = ["wait-for-auth.service"];
      };

      serviceConfig.ExecStartPre = [
        (getExe provisionOidcScript)
      ];

      containerConfig = {
        volumes = [
          "${runtimeOidcConfigPath}:/run/secrets/socialaccount_providers.json:ro"
        ];
        environments = {
          PAPERLESS_APPS = "allauth.socialaccount.providers.openid_connect";
          PAPERLESS_SOCIALACCOUNT_PROVIDERS_FILE = "/run/secrets/socialaccount_providers.json";
          PAPERLESS_SOCIAL_ACCOUNT_SYNC_GROUPS = "true";
          PAPERLESS_SOCIAL_ACCOUNT_SYNC_GROUPS_CLAIM = "groups";
          PAPERLESS_SOCIAL_ACCOUNT_SYNC_SUPERUSER_GROUP = cfg.oidc.groups.admin;
          PAPERLESS_SOCIAL_ACCOUNT_DEFAULT_GROUPS = cfg.oidc.groups.user;
        };
      };
    };
  };
}
