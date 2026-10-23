# Stack docs: <https://forgejo.org/docs/latest/>
{
  config,
  lib,
  pkgs,
  systemInfo,
  stackCommon,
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
in {
  imports = [./oidc.nix];

  options.hmStacks.${stack} = {
    enable = mkEnableOption stackMeta.displayName;

    # renovate: datasource=docker depName=codeberg.org/forgejo/forgejo
    imageVersion = mkOption {
      type = types.str;
      default = "15.0.10-rootless";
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

      user = mkOption {
        type = types.attrs;
        default = systemInfo.adminUser // {userName = "forgejo-admin";};
        description = "The administrative user record for initial setup or authentication. Cannot be `admin` as that username is reserved.";
      };

      password = mkOption {
        type = types.path;
        example = config.sops.secrets."${stack}/admin_password".path;
        description = "Path to a sensitive file (e.g., API key or cert) to be mounted into the container.";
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

    settingsFile = mkOption {
      type = types.nullOr (types.either types.path ini.type);
      apply = settings:
        if (settings != null && isAttrs settings)
        then (ini.generate "app.ini" settings)
        else settings;
      description = "Structured configuration settings for Forgejo.";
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
  };

  config = mkIf cfg.enable {
    hmStacks.${stack}.settingsFile = mkDefault (import ./settings-config.nix {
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
                FORGEJO__server__FS_JWT_SECRET_FILE = "/run/secrets/lfs_jwt_secret";
                FORGEJO__security__SECRET_KEY_FILE = "/run/secrets/secret_key";
                FORGEJO__security__INTERNAL_TOKEN_FILE = "/run/secrets/internal_token";
                FORGEJO__oauth2__JWT_SECRET_FILE = "/run/secrets/jwt_secret";
              }
              (mkIf (cfg.dbType == "postgres") {
                FORGEJO__database__DB_TYPE = "postgres";
                FORGEJO__database__HOST = "localhost:5432";
                FORGEJO__database__NAME = stack;
                FORGEJO__database__USER = "${dbUser}";
                FORGEJO__database__PASSWD_FILE = "/run/secrets/db_password";
              })
              (mkIf (cfg.dbType == "sqlite") {
                FORGEJO__database__DB_TYPE = "sqlite3";
                FORGEJO__database__PATH = "${cfg.giteaPath}/gitea.db";
              })
            ];
          };

          stack-files = mkIf (cfg.settingsFile != null) [
            "${cfg.settingsFile}:${dataDir}${configDir}/conf/app.ini:0640"
          ];

          serviceConfig = {
            ExecStartPost = mkIf cfg.adminProvisioning.enable (mkBefore [
              "-${getExe provisionAdminScript}"
            ]);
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
            (mkIf cfg.adminProvisioning.enable {
              "admin_password" = {source = cfg.adminProvisioning.password;};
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
