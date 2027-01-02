# Stack docs: <https://forgejo.org/docs/latest/>
{
  config,
  lib,
  pkgs,
  stackCommon,
  mkSettingsOption,
  mkUserType,
  ...
}:
with lib; let
  stack = "forgejo";
  stackMain = "${stack}-main";
  stackDb = "${stack}-db";

  stackMeta = {
    displayName = "Forgejo";
    group = "Web Apps";
    description = "Git Server";
  };

  dbUser = "${stack}_db_user";

  cfg = config.hmStacks.${stack};
  appCfg = config.virtualisation.quadlet.containers.${stackMain};
  dataDir = "${stackCommon.stacksDataDir}/${stack}";
  giteaPath = "/var/lib/gitea";
  configDir = "/custom";

  ini = pkgs.formats.ini {};

  provisionAdminScript = pkgs.callPackage ./provision-admin-user-create.nix {
    inherit cfg giteaPath configDir stackMain;
  };

  hasActionsSecrets =
    cfg.actionsSecrets.user
    != {}
    || cfg.actionsSecrets.orgs != {}
    || cfg.actionsSecrets.repos != {};

  provisionActionsSecretsScript = pkgs.callPackage ./provision-actions-secrets.nix {
    inherit cfg appCfg stackMain;
  };
in {
  imports = [./oidc.nix];

  options.hmStacks.${stack} = {
    enable = mkEnableOption stackMeta.displayName;

    sshPort = mkOption {
      type = types.str;
      default = "2222";
      description = "The external SSH port exposed on the host.";
    };

    jwtSecret = mkOption {
      type = types.path;
      description = "Path to a file containing the OAuth2 jwt secret.";
    };

    lfsJwtSecret = mkOption {
      type = types.path;
      description = "Path to a file containing the LFS JWT secret.";
    };

    secretKey = mkOption {
      type = types.path;
      description = "Path to a file containing the global secret key.";
    };

    internalToken = mkOption {
      type = types.path;
      description = "Path to a file containing the internal token.";
    };

    adminProvisioning = {
      enable = mkOption {
        type = types.bool;
        default = true;
        description = "Whether to automatically create an admin user on the first run.";
      };

      adminUser = mkOption {
        type = mkUserType {
          defaultUserName = "forgejo-admin";
          defaultEmail = stackCommon.adminUser.email;
          defaultDisplayName = stackCommon.adminUser.displayName;
        };
        default = {};
        description = "The administrative user record for initial setup or authentication. Cannot be `admin` as that username is reserved.";
      };

      adminPassword = mkOption {
        type = types.path;
        example = literalExpression ''config.sops.secrets."${stack}/admin_password".path'';
        description = "Path to the file containing the admin user password.";
      };
    };

    dbPassword = mkOption {
      type = types.path;
      example = literalExpression ''config.sops.secrets."${stack}/db_password".path'';
      description = "Path to the sops-managed PostgreSQL database password secret file.";
    };

    settings = mkSettingsOption {
      format = ini;
      fileName = "app.ini";
      default = null;
      description = ''
        Structured configuration settings for ${stackMeta.displayName}.
        Serialized to INI and mounted via `stack-files`. Override with a custom path to supply an external file.

        <https://forgejo.org/docs/latest/admin/config-cheat-sheet/>
      '';
    };

    actionsSecrets = {
      apiToken = mkOption {
        type = types.nullOr types.path;
        default = null;
        example = literalExpression ''config.sops.secrets."forgejo/api_token".path'';
        description = "Path to a sops-managed Forgejo PAT (`write:organization`, `write:repository`, and/or `write:user`) used to declaratively upsert Actions secrets via the local API on startup.";
      };

      user = mkOption {
        type = types.attrsOf types.path;
        default = {};
        example = literalExpression ''
          {
            NTFY_TOKEN = config.sops.secrets."ntfy/alert_publisher_token".path;
          }
        '';
        description = "User-scoped Actions secrets for the `apiToken` owner, mapping secret names to secret file paths.";
      };

      orgs = mkOption {
        type = types.attrsOf (types.attrsOf types.path);
        default = {};
        example = literalExpression ''
          {
            my-org = {
              NTFY_TOKEN = config.sops.secrets."ntfy/alert_publisher_token".path;
              RENOVATE_TOKEN = config.sops.secrets."forgejo/dep_updater_token".path;
            };
          }
        '';
        description = "Organization-scoped Actions secrets keyed by organization name, then secret name to secret file path.";
      };

      repos = mkOption {
        type = types.attrsOf (types.attrsOf types.path);
        default = {};
        example = literalExpression ''
          {
            "my-org/my-repo" = {
              DEPLOY_KEY = config.sops.secrets."myapp/deploy_key".path;
            };
          }
        '';
        description = "Repository-scoped Actions secrets keyed by `owner/repo`, then secret name to secret file path.";
      };
    };
  };

  config = mkIf cfg.enable {
    assertions = [
      {
        assertion = !hasActionsSecrets || cfg.actionsSecrets.apiToken != null;
        message = "forgejo.actionsSecrets requires `apiToken` when any `user`, `orgs`, or `repos` secrets are configured.";
      }
    ];
    hmStacks.${stack}.settings = mkDefault (import ./settings-config.nix {
      inherit cfg appCfg giteaPath;
    });

    virtualisation.quadlet = {
      pods.${stack} = {
        podConfig = {
          userns = "keep-id";

          publishPorts = ["${cfg.sshPort}:2222"];
        };
      };

      containers = {
        "${stackMain}" = {
          meta =
            stackMeta
            // {
              ip = mkDefault "${config.hmStacks.traefik.network.subnet}.31";
              port = mkDefault "3000";
              subdomain = mkDefault "git";
              healthPath = mkDefault "/api/healthz";
              healthConditions = mkDefault [
                "[STATUS] == 200"
                "[BODY].status == pass"
              ];
            };

          unitConfig = {
            Requires = ["${stackDb}.service"];
            After = ["${stackDb}.service"];
          };

          containerConfig = {
            image = mkDefault "codeberg.org/forgejo/forgejo:17.0.5-rootless";

            pod = "${stack}.pod";
            user = stackCommon.uidGid;

            healthCmd = "curl -fsS -o /dev/null --connect-timeout 2 --max-time 3 --noproxy '*' http://127.0.0.1:${appCfg.meta.port}${appCfg.meta.healthPath}";

            volumes = [
              "${pkgs.tzdata}/share/zoneinfo:/usr/share/zoneinfo:ro"
              "${dataDir}:${giteaPath}:rw"
            ];

            environments = {
              USER_UID = "1000";
              USER_GID = "100";
              FORGEJO__server__LFS_JWT_SECRET_URI = "file:/run/secrets/lfs_jwt_secret";
              FORGEJO__security__SECRET_KEY_URI = "file:/run/secrets/secret_key";
              FORGEJO__security__INTERNAL_TOKEN_URI = "file:/run/secrets/internal_token";
              FORGEJO__oauth2__JWT_SECRET_URI = "file:/run/secrets/jwt_secret";
              FORGEJO__database__DB_TYPE = "postgres";
              FORGEJO__database__HOST = "localhost:5432";
              FORGEJO__database__NAME = stack;
              FORGEJO__database__USER = "${dbUser}";
              FORGEJO__database__PASSWD_URI = "file:/run/secrets/db_password";
            };
          };

          stack-files = mkIf (cfg.settings != null) [
            "${cfg.settings}:${dataDir}${configDir}/conf/app.ini"
          ];

          serviceConfig = {
            ExecStartPost = mkMerge [
              (mkIf cfg.adminProvisioning.enable (mkBefore [
                "-${getExe provisionAdminScript}"
              ]))
              (mkIf hasActionsSecrets [
                "-${getExe provisionActionsSecretsScript}"
              ])
            ];
          };

          stack-secrets = {
            "lfs_jwt_secret" = {source = cfg.lfsJwtSecret;};
            "secret_key" = {source = cfg.secretKey;};
            "internal_token" = {source = cfg.internalToken;};
            "jwt_secret" = {source = cfg.jwtSecret;};
            "db_password" = {source = cfg.dbPassword;};
          };
        };

        ${stackDb} = {
          backup-ext.type = "postgres";

          meta = {
            parent = stack;
            displayName = "${stackMeta.displayName} Database";
            description = "PostgreSQL database for ${stackMeta.displayName}";
          };

          containerConfig = {
            image = mkDefault stackCommon.images.postgres;
            pod = "${stack}.pod";

            healthCmd = "pg_isready -d ${stack} -U ${dbUser}";
            healthInterval = "20s";

            volumes = [
              "${dataDir}/db:/var/lib/postgresql:rw,U"
            ];

            environments = {
              POSTGRES_DB = stack;
              POSTGRES_USER = "${dbUser}";
              POSTGRES_PASSWORD_FILE = "/run/secrets/db_password";
            };
          };

          stack-secrets = {
            "db_password" = {source = cfg.dbPassword;};
          };
        };
      };
    };
  };
}
