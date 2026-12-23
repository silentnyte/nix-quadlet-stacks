# OIDC configuration for Jellyfin
#
# ### Plugin Management
#
# You can install plugins using these resources:
# - **jellyfin-plugin-sso**: [manifest](https://raw.githubusercontent.com/9p4/jellyfin-plugin-sso/manifest-release/manifest.json)
#   - [9p4/jellyfin-plugin-sso](https://github.com/9p4/jellyfin-plugin-sso)
#
# > [!IMPORTANT]
# > Always restart the container after enabling a new plugin.
{
  config,
  lib,
  pkgs,
  stackCommon,
  mkSettingsOption,
  linesFormat,
  ...
}:
with lib; let
  stack = "jellyfin";
  cfg = config.hmStacks.${stack};
  appCfg = config.virtualisation.quadlet.containers.${stack};
  oidcCfg = config.hmStacks.authelia.oidc;
  dataDir = "${stackCommon.stacksDataDir}/${stack}";
in {
  options.hmStacks.${stack}.oidc = {
    enable =
      mkEnableOption "OIDC login with Authelia"
      // {
        description = ''
          Whether to enable OIDC login with Authelia. This will register an OIDC client in Authelia
          and setup the necessary configuration file.

          The plugin configuration will be automatically provided, the plugin itself has to be installed in the
          Jellyfin Web-UI tho.

          For details, see:

          - <https://www.authelia.com/integration/openid-connect/clients/jellyfin/>
          - <https://github.com/9p4/jellyfin-plugin-sso>
        '';
      };

    clientSecret = mkOption {
      type = types.path;
      description = "Path to the file containing the OIDC client secret.";
    };

    clientSecretHash = mkOption {
      type = types.path;
      description = "Path to the file containing the pre-hashed OIDC client secret.";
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

    branding = mkSettingsOption {
      format = linesFormat;
      fileName = "branding.xml";
      default = import ./settings-branding.nix {inherit appCfg;};
      description = "XML content or file path for Jellyfin `branding.xml`.";
    };

    ssoAuth = mkSettingsOption {
      format = linesFormat;
      fileName = "SSO-Auth.xml";
      default = import ./settings-sso-auth.nix {inherit stack cfg stackCommon;};
      description = "XML content or file path for Jellyfin `SSO-Auth.xml`.";
    };
  };

  config = mkIf (cfg.enable && cfg.oidc.enable) {
    # Bootstrap LLDAP groups and custom user schema for OIDC role mapping
    hmStacks.lldap.bootstrap.groups = mkIf config.hmStacks.lldap.enable {
      ${cfg.oidc.groups.admin} = {};
      ${cfg.oidc.groups.user} = {};
    };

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
          "${appCfg.meta.externalUrl}/sso/OID/redirect/authelia"
          "${appCfg.meta.externalUrl}/sso/OID/r/authelia"
        ];
        scopes = ["openid" "profile" "groups"];
        response_types = ["code"];
        grant_types = ["authorization_code"];
        access_token_signed_response_alg = "none";
        userinfo_signed_response_alg = "none";
        token_endpoint_auth_method = "client_secret_post";
      };
    };

    virtualisation.quadlet.containers.${stack} = {
      serviceConfig = {
        ExecStartPre = [
          "${pkgs.coreutils}/bin/mkdir -p ${dataDir}/data/plugins/configurations"
          "${pkgs.coreutils}/bin/cp -f ${cfg.oidc.branding} ${dataDir}/branding.xml"
          "${pkgs.coreutils}/bin/chmod 644 ${dataDir}/branding.xml"
          "${pkgs.coreutils}/bin/cp -f ${cfg.oidc.ssoAuth} ${dataDir}/data/plugins/configurations/SSO-Auth.xml"
          "${pkgs.coreutils}/bin/chmod 644 ${dataDir}/data/plugins/configurations/SSO-Auth.xml"
          "${pkgs.bash}/bin/sh -c 'secret=$(${pkgs.coreutils}/bin/cat ${cfg.oidc.clientSecret}); ${pkgs.gnused}/bin/sed -i \"s|__OIDC_SECRET__|$secret|g\" ${dataDir}/data/plugins/configurations/SSO-Auth.xml'"
        ];
      };

      stack-secrets = {
        "oidc_client_secret" = {source = cfg.oidc.clientSecret;};
      };
    };
  };
}
