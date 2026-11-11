{
  config,
  lib,
  pkgs,
  stackCommon,
  mkSettingsOption,
  ...
}:
with lib; let
  stack = "openobserve";
  stackDex = "${stack}-dex";
  cfg = config.hmStacks.${stack};
  appCfg = config.virtualisation.quadlet.containers.${stack};
  dexCfg = config.virtualisation.quadlet.containers.${stackDex};
  configDir = "${stackCommon.stacksConfigDir}/${stack}";
  oidcCfg = config.hmStacks.authelia.oidc;
  dexHost = removePrefix "https://" dexCfg.meta.externalUrl;
  yaml = pkgs.formats.yaml {};
in {
  options.hmStacks.${stack}.oidc = {
    enable = mkEnableOption ''
      OIDC login with Authelia for OpenObserve.
      Registers an OIDC client in Authelia and configures OpenObserve's built-in
      Dex OIDC connector to use Authelia as the upstream identity provider.

      <https://www.authelia.com/integration/openid-connect/introduction/>
      <https://openobserve.ai/docs/user-guide/identity-and-access-management/sso/#oidc>
    '';

    # renovate: datasource=docker depName=docker.io/dexidp/dex
    imageVersionDex = mkOption {
      type = types.str;
      default = "v2.46.1-alpine";
      description = "The specific container image tag/version to deploy for Dex.";
    };

    dexPort = mkOption {
      type = types.str;
      default = "5556";
      description = "The internal container port exposed for Dex.";
    };

    clientSecret = mkOption {
      type = types.path;
      default = config.hmStacks.authelia.oidc.defaultclientSecret;
      description = "Path to the raw OIDC client secret file (O2_DEX_CLIENT_SECRET_FILE).";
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

    settings = mkSettingsOption {
      format = yaml;
      fileName = "config.docker.yaml";
      default = {};
      description = ''
        Structured configuration settings for Dex (OpenObserve SSO).
        Serialized to YAML and mounted via `stack-files`. Override with a custom path to supply an external file.

        <https://dexidp.io/docs/configuration/>
      '';
    };

    groups = {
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
  };

  config = mkIf (cfg.enable && cfg.oidc.enable) {
    hmStacks.${stack}.oidc.settings = mkDefault (
      import ./settings-config-docker.nix stack stackCommon appCfg dexCfg
    );

    # Register OIDC client in Authelia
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
          "${dexCfg.meta.externalUrl}/dex/callback"
        ];
        scopes = ["openid" "profile" "email" "groups"];
        response_types = ["code"];
        grant_types = ["authorization_code"];
        token_endpoint_auth_method = "client_secret_post";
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

    hmStacks.lldap.bootstrap.groups = mkIf config.hmStacks.lldap.enable {
      ${cfg.oidc.groups.admin} = {};
      ${cfg.oidc.groups.editor} = {};
      ${cfg.oidc.groups.viewer} = {};
    };

    virtualisation.quadlet.containers.${stack} = {
      unitConfig = {
        Requires = "${stackDex}.service";
        After = "${stackDex}.service";
      };

      stack-secrets = {
        "o2_dex_client_secret" = {
          source = cfg.oidc.clientSecret;
          type = "env";
          target = "O2_DEX_CLIENT_SECRET";
        };
      };

      containerConfig = {
        addHosts = ["${dexHost}:169.254.1.2"];

        environments = {
          # OIDC via Authelia using OpenObserve's built-in Dex connector
          # <https://openobserve.ai/docs/user-guide/identity-and-access-management/sso/#oidc
          O2_DEX_ENABLED = "true";
          O2_DEX_CLIENT_ID = stack;
          # O2_DEX_CLIENT_SECRET is injected via stack-secrets (env type)
          O2_DEX_BASE_URL = "${dexCfg.meta.externalUrl}/dex";
          O2_DEX_REDIRECT_URL = "${appCfg.meta.externalUrl}/config/redirect";
          O2_CALLBACK_URL = "${appCfg.meta.externalUrl}/web/cb";
          O2_DEX_SCOPES = "openid profile email groups offline_access";
          O2_DEX_GROUP_ATTRIBUTE = "css"; # css groups
          O2_DEX_ROLE_ATTRIBUTE = "cn"; # cn roles
          O2_DEX_DEFAULT_ORG = "default";
        };
      };
    };

    # <https://github.com/openobserve/openobserve/issues/5373#issuecomment-2597518363>
    virtualisation.quadlet.containers.${stackDex} = {
      meta = {
        parent = stack;
        displayName = "${appCfg.meta.displayName} Dex";
        description = "Dex OIDC connector for ${appCfg.meta.displayName}";
        port = mkDefault cfg.oidc.dexPort;
        subdomain = mkDefault "dex";
      };

      homepage-ext.enable = false;

      unitConfig = {
        After = ["wait-for-auth.service"];
        Requires = ["wait-for-auth.service"];
      };

      stack-files = [
        "${cfg.oidc.settings}:${configDir}/dex/config.docker.yaml:0440"
      ];

      stack-secrets = {
        "o2_dex_client_secret" = {
          source = cfg.oidc.clientSecret;
          type = "env";
          target = "O2_DEX_CLIENT_SECRET";
        };
      };

      containerConfig = {
        image = "docker.io/dexidp/dex:${cfg.oidc.imageVersionDex}";

        healthCmd = null;

        volumes = [
          "${pkgs.tzdata}/share/zoneinfo:/usr/share/zoneinfo:ro"
          "${configDir}/dex:/etc/dex:rw"
          "openobserve-dex-data:/var/dex:rw"
        ];
      };
    };
  };
}
