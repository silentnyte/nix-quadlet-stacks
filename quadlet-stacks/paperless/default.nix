# Stack docs: <https://docs.paperless-ngx.com/>
{
  config,
  lib,
  systemInfo,
  stackCommon,
  hmUser,
  ...
}:
with lib; let
  stack = "paperless";
  stackMain = "${stack}-main";
  stackRedis = "${stack}-redis";
  stackDb = "${stack}-db";
  stackFtp = "${stack}-ftp";
  stackMeta = {
    displayName = "Paperless";
    group = "Web Apps";
    description = "Archives and indexes digital documents";
  };

  cfg = config.hmStacks.${stack};
  appCfg = config.virtualisation.quadlet.containers.${stackMain};
  dataDir = "${stackCommon.stacksDataDir}/${stack}";
  mediaDir = "${stackCommon.stacksMediaDir}/${stack}";
in {
  imports = [./oidc.nix];

  options.hmStacks.${stack} = {
    enable = mkEnableOption stackMeta.displayName;

    imageVersion = mkOption {
      type = types.str;
      default = "latest";
      description = "The specific container image tag/version to deploy.";
    };

    imageVersionRedisValkey = mkOption {
      type = types.str;
      default = stackCommon.imageVersionRedisValkey;
      description = "The specific container image tag/version to deploy for redis.";
    };

    imageVersionPostgres = mkOption {
      type = types.str;
      default = stackCommon.imageVersionPostgres;
      description = "The specific container image tag/version to deploy for postgres.";
    };

    imageVersionFtp = mkOption {
      type = types.str;
      default = "latest";
      description = "The specific container image tag/version to deploy for ftp server.";
    };

    secretKey = mkOption {
      type = types.path;
      example = config.sops.secrets."${stack}/secret_key".path;
      description = "Path to a sensitive file (e.g., API key or cert) to be mounted into the container.";
    };

    adminProvisioning = {
      enable = mkOption {
        type = types.bool;
        default = true;
        description = "Whether to automatically create an admin user on the first run";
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
    };

    dbPassword = mkOption {
      type = types.path;
      example = config.sops.secrets."${stack}/db_password".path;
      description = "Path to a sensitive file (e.g., API key or cert) to be mounted into the container.";
    };

    ftp = {
      enable = mkEnableOption "FTP server";
      ftpPassword = mkOption {
        type = types.path;
        example = config.sops.secrets."${stack}/ftp_password".path;
        description = "Path to a sensitive file (e.g., API key or cert) to be mounted into the container.";
      };
      port = mkOption {
        type = types.str;
        default = "21";
        description = "The FTP port.";
      };
      passivePorts = mkOption {
        type = types.str;
        default = "40000-40009";
        description = "The FTP passive ports range.";
      };
    };
  };

  config = mkIf cfg.enable {
    virtualisation.quadlet = {
      pods.${stack} = {
        podConfig = {
          userns = "keep-id";

          volumes =
            [
              "${cfg.secretKey}:/run/secrets/secret_key:ro"
              "${cfg.dbPassword}:/run/secrets/db_password:ro"
            ]
            ++ optional cfg.ftp.enable "${cfg.ftp.ftpPassword}:/run/secrets/ftp_password:ro"
            ++ optional cfg.adminProvisioning.enable "${cfg.adminProvisioning.adminPassword}:/run/secrets/admin_password:ro";
        };
      };

      containers =
        {
          ${stackMain} = {
            meta =
              stackMeta
              // {
                port = mkDefault "8000";
              };

            unitConfig = {
              Requires = [
                "${stackRedis}.service"
                "${stackDb}.service"
              ];
              After = [
                "${stackRedis}.service"
                "${stackDb}.service"
              ];
            };

            containerConfig = {
              image = "ghcr.io/paperless-ngx/paperless-ngx:${cfg.imageVersion}";
              pod = "${stack}.pod";
              # user = "1000:100";

              volumes = [
                "${dataDir}/data:/usr/src/paperless/data:rw"
                "${mediaDir}/media:/usr/src/paperless/media:rw"
                "${mediaDir}/export:/usr/src/paperless/export:rw"
                "${mediaDir}/consume:/usr/src/paperless/consume:rw"
              ];

              # <https://docs.paperless-ngx.com/configuration/>
              environments =
                {
                  PAPERLESS_REDIS = "redis://${stackRedis}:6379";
                  PAPERLESS_DBHOST = "${stackDb}";
                  PAPERLESS_DBUSER = "${stack}_db_user";
                  PAPERLESS_DBPASS_FILE = "/run/secrets/db_password";
                  PAPERLESS_SECRET_KEY_FILE = "/run/secrets/secret_key";
                  PAPERLESS_URL = appCfg.meta.externalUrl;
                  USERMAP_UID = toString hmUser.uid;
                  USERMAP_GID = toString hmUser.gid;
                }
                // optionalAttrs cfg.adminProvisioning.enable {
                  PAPERLESS_ADMIN_USER = cfg.adminProvisioning.adminUser.userName;
                  PAPERLESS_ADMIN_MAIL = cfg.adminProvisioning.adminUser.email;
                  PAPERLESS_ADMIN_PASSWORD_FILE = "/run/secrets/admin_password";
                };
            };
          };

          ${stackRedis} = {
            meta = {
              parent = stack;
              displayName = "${stackMeta.displayName} Redis";
              description = "In-memory cache for ${stackMeta.displayName}";
            };

            containerConfig = {
              image = "docker.io/valkey/valkey:${cfg.imageVersionRedisValkey}";
              pod = "${stack}.pod";
              exec = "valkey-server --bind 127.0.0.1";
            };
          };

          ${stackDb} = {
            meta = {
              parent = stack;
              displayName = "${stackMeta.displayName} Database";
              description = "PostgreSQL database for ${stackMeta.displayName}";
            };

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
          };
        }
        // optionalAttrs cfg.ftp.enable {
          ${stackFtp} = {
            meta = {
              parent = stack;
              displayName = "${stackMeta.displayName} FTP";
              description = "FTP server for ${stackMeta.displayName} consumption";
            };

            containerConfig = {
              image = "docker.io/garethflowers/ftp-server:${cfg.imageVersionFtp}";
              pod = "${stack}.pod";

              volumes = [
                "${mediaDir}/consume:/home/${stack}_ftp_user:rw"
              ];

              secrets = [
                "ftp_password,type=env,target=FTP_PASS"
              ];

              environments = {
                FTP_USER = "${stack}_ftp_user";
              };

              publishPorts = [
                "${cfg.ftp.port}:21"
                "${cfg.ftp.passivePorts}:${cfg.ftp.passivePorts}"
              ];
            };
          };
        };
    };
  };
}
