# Stack docs: <https://github.com/lldap/lldap#about>
#
# ### Declarative Provisioning
# For detailed instructions on declaratively managing users, groups, schemas, and multi-user sops secrets, refer to the [LLDAP Provisioning Guide](./PROVISION.md).
{
  config,
  lib,
  pkgs,
  systemInfo,
  stackCommon,
  mkSettingsOption,
  ...
}:
with lib; let
  stack = "lldap";
  stackMeta = {
    displayName = "LLDAP";
    group = "Security";
    description = "Provides lightweight LDAP user directory services";
  };

  cfg = config.hmStacks.${stack};
  dataDir = "${stackCommon.stacksDataDir}/${stack}";

  toml = pkgs.formats.toml {};
in {
  imports = [
    ./provision-users.nix
  ];

  options.hmStacks.${stack} = {
    enable = mkEnableOption stackMeta.displayName;

    # renovate: datasource=docker depName=ghcr.io/lldap/lldap
    imageVersion = mkOption {
      type = types.str;
      default = "2026-09-22-alpine-rootless";
      description = "The specific container image tag/version to deploy.";
    };

    settings = mkSettingsOption {
      format = toml;
      fileName = "lldap_config.toml";
      description = ''
        Structured configuration settings for ${stackMeta.displayName}.
        Serialized to TOML and mounted via `stack-files`. Override with a custom path to supply an external file.

        <https://github.com/lldap/lldap#client-configuration>
      '';
    };

    baseDn = mkOption {
      type = types.str;
      default =
        if systemInfo ? domain
        then concatStringsSep "," (map (p: "DC=${p}") (splitString "." systemInfo.domain))
        else "DC=example,DC=com";
      description = "The base Distinguished Name for LDAP.";
    };

    adminUser = mkOption {
      type = types.attrs;
      default = systemInfo.adminUser;
      description = "The administrative user record for initial setup or authentication.";
    };

    adminPassword = mkOption {
      type = types.path;
      example = config.sops.secrets."${stack}/admin_password".path;
      description = "Path to a sensitive file (e.g., API key or cert) to be mounted into the container.";
    };

    jwtSecret = mkOption {
      type = types.path;
      example = config.sops.secrets."${stack}/jwt_secret".path;
      description = "Path to a sensitive file (e.g., API key or cert) to be mounted into the container.";
    };

    keySeed = mkOption {
      type = types.path;
      example = config.sops.secrets."${stack}/key_seed".path;
      description = "Path to a sensitive file (e.g., API key or cert) to be mounted into the container.";
    };

    forceUpdatePrivateKey = mkOption {
      type = types.str;
      default = "false";
      description = "Whether to force update the private key on startup.";
    };

    forceLdapUserPassReset = mkOption {
      type = types.str;
      default = "false";
      description = "Whether to force resetting the LDAP user passwords to bootstrap values on startup.";
    };
  };

  config = mkIf cfg.enable {
    hmStacks.${stack}.settings = mkDefault (import ./settings-config.nix {inherit cfg;});

    virtualisation.quadlet.containers.${stack} = {
      backup-ext = {
        type = "sqlite";
        paths = ["${dataDir}/users.db"];
      };

      meta =
        stackMeta
        // {
          alertTier = mkDefault 5;
          port = mkDefault "17170";
          subdomain = mkDefault "ldap";
          healthPath = mkDefault "/";
          healthConditions = mkDefault [
            "[CONNECTED] == true"
          ];
        };

      unitConfig = {
        Wants = [
          "podman-user-wait-network-online.service"
        ];
        After = [
          "podman-user-wait-network-online.service"
        ];
      };

      stack-secrets = {
        "admin_password" = {source = cfg.adminPassword;};
        "jwt_secret" = {source = cfg.jwtSecret;};
        "key_seed" = {source = cfg.keySeed;};
      };

      stack-files = [
        "${cfg.settings}:${dataDir}/lldap_config.toml"
      ];

      containerConfig = {
        image = "ghcr.io/lldap/lldap:${cfg.imageVersion}";

        userns = "keep-id";
        user = "1000:100";

        # Dockerfile HEALTHCHECK "/app/lldap healthcheck --config-file /data/lldap_config.toml"
        # healthStartupCmd = "wget -q -O /dev/null -T 3 -t 1 -Y off -nv http://127.0.0.1:${appCfg.meta.port}${appCfg.meta.healthPath}";
        healthCmd = "/app/lldap healthcheck --config-file /data/lldap_config.toml";

        volumes = [
          "${dataDir}:/data:rw"
        ];

        environments = {
          LLDAP_LDAP_USER_PASS_FILE = "/run/secrets/admin_password";
          LLDAP_JWT_SECRET_FILE = "/run/secrets/jwt_secret";
          LLDAP_KEY_SEED_FILE = "/run/secrets/key_seed";
          LLDAP_FORCE_UPDATE_PRIVATE_KEY = cfg.forceUpdatePrivateKey;
          LLDAP_FORCE_LDAP_USER_PASS_RESET = cfg.forceLdapUserPassReset;
        };
      };
    };
  };
}
