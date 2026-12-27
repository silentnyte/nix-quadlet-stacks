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

  configDir =
    if cfg.giteaPath == "/var/lib/gitea"
    then "/custom"
    else "";

  ini = pkgs.formats.ini {};

  provisionAdminScript = pkgs.callPackage ./provision-admin-user-create.nix {
    inherit cfg configDir stackMain;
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

    # renovate: datasource=docker depName=codeberg.org/forgejo/forgejo
    imageVersion = mkOption {
      type = types.str;
      default = "17.0.5-rootless";
      description = "The specific container image tag/version to deploy.";
    };

    imageVersionPostgres = mkOption {
      type = types.str;
      default = stackCommon.imageVersionPostgres;
      description = "The PostgreSQL container image tag/version.";
    };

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
        example = config.sops.secrets."${stack}/admin_password".path;
        description = "Path to the file containing the admin user password.";
      };
    };

    dbType = mkOption {
      type = types.enum ["sqlite" "postgres"];
      default = "postgres";
      description = "Type of the database to use.";
    };
    dbPassword = mkOption {
      type = types.nullOr types.path;
      example = config.sops.secrets."${stack}/db_password".path;
      description = "Path to a sensitive file (e.g., API key or cert) to be mounted into the container.";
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
    giteaPath = mkOption {
      type = types.str;
      default = "/var/lib/gitea";
      description = ''        Path to gitea directory
        rootless = /var/lib/gitea
        standard = /data/gitea
      '';
    };

    requireSignInView = mkOption {
      type = types.bool;
      default = true;
      description = "Whether to require sign-in to view any pages or repositories in Forgejo.";
    };

    actionsSecrets = {
      apiToken = mkOption {
        type = types.nullOr types.path;
        default = null;
        example = config.sops.secrets."forgejo/api_token".path;
        description = "Path to a sops-managed Forgejo PAT (`write:organization`, `write:repository`, and/or `write:user`) used to declaratively upsert Actions secrets via the local API on startup.";
      };

      user = mkOption {
        type = types.attrsOf types.path;
        default = {};
        example = literalExpression ''
          {
            NTFY_TOKEN = config.sops.secrets."ntfy/ntfy_alert_token".path;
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
              NTFY_TOKEN = config.sops.secrets."ntfy/ntfy_alert_token".path;
              RENOVATE_TOKEN = config.sops.secrets."forgejo/renovate_token".path;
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
      inherit cfg appCfg;
    });

    virtualisation.quadlet = {
      pods.${stack} = mkIf (cfg.dbType == "postgres") {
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

          unitConfig = mkIf (cfg.dbType == "postgres") {
            Requires = ["${stackDb}.service"];
            After = ["${stackDb}.service"];
          };

          containerConfig = {
            image = "codeberg.org/forgejo/forgejo:${cfg.imageVersion}";

            pod = mkIf (cfg.dbType == "postgres") "${stack}.pod";

            userns = mkIf (cfg.dbType == "sqlite") "keep-id";
            user = "1000:100";

            healthCmd = "curl -fsS -o /dev/null --connect-timeout 2 --max-time 3 --noproxy '*' http://127.0.0.1:${appCfg.meta.port}${appCfg.meta.healthPath}";

            volumes = [
              "${pkgs.tzdata}/share/zoneinfo:/usr/share/zoneinfo:ro"
              "${dataDir}:${cfg.giteaPath}:rw"
            ];

            environments = mkMerge [
              {
                USER_UID = "1000";
                USER_GID = "100";
                FORGEJO__server__LFS_JWT_SECRET_URI = "file:/run/secrets/lfs_jwt_secret";
                FORGEJO__security__SECRET_KEY_URI = "file:/run/secrets/secret_key";
                FORGEJO__security__INTERNAL_TOKEN_URI = "file:/run/secrets/internal_token";
                FORGEJO__oauth2__JWT_SECRET_URI = "file:/run/secrets/jwt_secret";
              }
              (mkIf (cfg.dbType == "postgres") {
                FORGEJO__database__DB_TYPE = "postgres";
                FORGEJO__database__HOST = "localhost:5432";
                FORGEJO__database__NAME = stack;
                FORGEJO__database__USER = "${dbUser}";
                FORGEJO__database__PASSWD_URI = "file:/run/secrets/db_password";
              })
              (mkIf (cfg.dbType == "sqlite") {
                FORGEJO__database__DB_TYPE = "sqlite3";
                FORGEJO__database__PATH = "${cfg.giteaPath}/gitea.db";
              })
            ];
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

          stack-secrets = mkMerge [
            {
              "lfs_jwt_secret" = {source = cfg.lfsJwtSecret;};
              "secret_key" = {source = cfg.secretKey;};
              "internal_token" = {source = cfg.internalToken;};
              "jwt_secret" = {source = cfg.jwtSecret;};
            }
            (mkIf (cfg.dbType == "postgres") {
              "db_password" = {source = cfg.dbPassword;};
            })
          ];
        };

        ${stackDb} = mkIf (cfg.dbType == "postgres") {
          backup-ext.type = "postgres";

          meta = {
            parent = stack;
            displayName = "${stackMeta.displayName} Database";
            description = "PostgreSQL database for ${stackMeta.displayName}";
          };

          containerConfig = {
            image = "docker.io/postgres:${cfg.imageVersionPostgres}";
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
