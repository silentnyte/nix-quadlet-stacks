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

  stackMetadata = {
    displayName = "Forgejo";
    group = "Web Apps";
    description = "Git Server";
  };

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
    enable = mkEnableOption stackMetadata.displayName;

    imageVersion = mkOption {
      type = types.str;
      default = "stable";
      description = "The specific container image tag/version to deploy.";
    };

    imageVersionPostgres = mkOption {
      type = types.str;
      default = stackCommon.imageVersionPostgres;
      description = "The PostgreSQL container image tag/version.";
    };

    port = mkOption {
      type = types.str;
      default = "3000";
      description = "The internal container HTTP port.";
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

          networks = ["${config.hmStacks.traefik.network.name}:ip=${config.hmStacks.traefik.network.subnet}.31"];
        };
      };

      containers = {
        "${stackMain}" = {
          inherit stackMetadata;

          unitConfig = mkIf (cfg.dbType == "postgres") {
            Requires = ["${stackDb}.service"];
            After = ["${stackDb}.service"];
          };

          containerConfig = {
            image = "codeberg.org/forgejo/forgejo:${cfg.imageVersion}";

            pod = mkIf (cfg.dbType == "postgres") "${stack}.pod";
            # userns = mkIf (cfg.dbType == "sqlite") "keep-id";
            user = "1000:100";

            volumes = [
              "${pkgs.tzdata}/share/zoneinfo:/usr/share/zoneinfo:ro"
              "${dataDir}:${cfg.giteaPath}:rw"
            ];

            notify = "healthy";
            healthCmd = "curl -s -f http://localhost:3000 || exit 1";
            healthInterval = "10s";
            healthTimeout = "10s";
            healthRetries = 5;
            healthStartPeriod = "5s";
            healthOnFailure = "kill";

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
                FORGEJO__database__USER = "${stack}_db_user";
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

          traefik-ext = {
            enable = true;
            subdomain = "git";
            inherit (cfg) port;
            internalHost = stack;
          };

          homepage-ext = {
            enable = true;
            icon = "forgejo";
          };

          gatus-ext = {
            enable = true;
            endpoint = "/api/healthz";
            conditions = [
              "[STATUS] == 200"
              "[BODY].status == pass"
            ];
          };
        };

        ${stackDb} = mkIf (cfg.dbType == "postgres") {
          containerConfig = {
            image = "docker.io/postgres:${cfg.imageVersionPostgres}";
            pod = "${stack}.pod";

            volumes = [
              "${dataDir}/db:/var/lib/postgresql:rw"
            ];

            environments = {
              POSTGRES_DB = stack;
              POSTGRES_USER = "${stack}_db_user";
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
