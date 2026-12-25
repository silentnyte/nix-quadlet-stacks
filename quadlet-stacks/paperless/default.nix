# Stack docs: <https://docs.paperless-ngx.com/>
#
# ### Initial Group Setup (Post-Deployment)
#
# On a fresh deployment, Paperless does not create user groups in Django by default.
# To allow non-admin SSO users in `paperless_user` to access the UI without a `403 Forbidden` error:
#
# 1. Log into Paperless as an administrator (using the local admin credentials or an account in `paperless_admin`).
# 2. Navigate to: **Manage -> Users & Groups -> Groups -> Add Group**.
# 3. Set the Name to `paperless_user` (or the value configured in `hmStacks.paperless.oidc.groups.user`).
# 4. Assign the standard user permissions:
#    - `documents`: Can view/add/change/delete document
#    - `documents`: Can view/add/change/delete tag, correspondent, document type, storage path
#    - `documents`: Can view/add/change/delete saved view & filter rule
#    - `documents`: Can view/add/change ui settings (**Required** for the web UI to load)
# 5. Save the group. Incoming SSO users in `paperless_user` will now automatically sync to this group and inherit its permissions upon login.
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
  stackTika = "${stack}-tika";
  stackGotenberg = "${stack}-gotenberg";
  stackMeta = {
    displayName = "Paperless";
    group = "General";
    description = "Document Management System";
  };

  dbUser = "${stack}_db_user";
  ftpUser = "${stack}_ftp_user";

  cfg = config.hmStacks.${stack};
  appCfg = config.virtualisation.quadlet.containers.${stackMain};
  dataDir = "${stackCommon.stacksDataDir}/${stack}";
  mediaDir = "${stackCommon.stacksMediaDir}/${stack}";
in {
  imports = [./oidc.nix];

  options.hmStacks.${stack} = {
    enable = mkEnableOption stackMeta.displayName;

    # renovate: datasource=docker depName=ghcr.io/paperless-ngx/paperless-ngx
    imageVersion = mkOption {
      type = types.str;
      default = "3.6.3";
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

    # renovate: datasource=docker depName=docker.io/garethflowers/ftp-server
    imageVersionFtp = mkOption {
      type = types.str;
      default = "0.10.0";
      description = "The specific container image tag/version to deploy for ftp server.";
    };

    # renovate: datasource=docker depName=docker.io/apache/tika
    imageVersionTika = mkOption {
      type = types.str;
      default = "3.4.0.0";
      description = "The specific container image tag/version to deploy for Apache Tika.";
    };

    # renovate: datasource=docker depName=docker.io/gotenberg/gotenberg
    imageVersionGotenberg = mkOption {
      type = types.str;
      default = "9.16.0";
      description = "The specific container image tag/version to deploy for Gotenberg.";
    };

    enableTika = mkOption {
      type = types.bool;
      default = false;
      description = ''
        Whether to enable Tika and Gotenberg to process Office and e-mail files with OCR.

        See <https://docs.paperless-ngx.com/configuration/#tika>
      '';
    };

    secretKey = mkOption {
      type = types.path;
      example = config.sops.secrets."${stack}/secret_key".path;
      description = ''
        Path to the file containing the Paperless secret key.

        See <https://docs.paperless-ngx.com/configuration/#PAPERLESS_SECRET_KEY>
      '';
    };

    adminProvisioning = {
      enable = mkOption {
        type = types.bool;
        default = true;
        description = ''
          Whether to automatically create an admin user on the first run.
          If set to false, an admin user can be manually created using the `createsuperuser` command.

          See <https://docs.paperless-ngx.com/administration/#create-superuser>
        '';
      };
      adminUser = mkOption {
        type = types.attrs;
        default = systemInfo.adminUser;
        description = "The administrative user record for initial setup or authentication.";
      };
      adminPassword = mkOption {
        type = types.path;
        example = config.sops.secrets."${stack}/admin_password".path;
        description = "Path to the file containing the admin user password.";
      };
    };

    extraEnv = mkOption {
      type = types.attrsOf types.str;
      default = {};
      description = ''
        Extra environment variables to set for the Paperless container.

        See <https://docs.paperless-ngx.com/configuration>
      '';
    };

    dbPassword = mkOption {
      type = types.path;
      example = config.sops.secrets."${stack}/db_password".path;
      description = "Path to the file containing the database password for Paperless.";
    };

    ftp = {
      enable = mkEnableOption "FTP server";
      ftpPassword = mkOption {
        type = types.path;
        example = config.sops.secrets."${stack}/ftp_password".path;
        description = "Path to the file containing the FTP password.";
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
      publicIP = mkOption {
        type = types.nullOr types.str;
        default = systemInfo.hostIP;
        description = "Public IP address for the FTP server (useful for passive mode NAT traversal).";
      };
    };
  };

  config = mkIf cfg.enable {
    virtualisation.quadlet = {
      pods.${stack} = {
        podConfig = {
          userns = "keep-id";

          addHosts =
            [
              "${stackMain}:127.0.0.1"
              "${stackRedis}:127.0.0.1"
              "${stackDb}:127.0.0.1"
            ]
            ++ optionals cfg.enableTika [
              "${stackTika}:127.0.0.1"
              "${stackGotenberg}:127.0.0.1"
            ];

          volumes =
            [
              "${cfg.secretKey}:/run/secrets/secret_key:ro"
              "${cfg.dbPassword}:/run/secrets/db_password:ro"
            ]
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
                healthPath = mkDefault "/";
                healthConditions = mkDefault ["[STATUS] == any(200, 302)"];
              };

            unitConfig = {
              Requires =
                [
                  "${stackRedis}.service"
                  "${stackDb}.service"
                ]
                ++ optionals cfg.enableTika [
                  "${stackTika}.service"
                  "${stackGotenberg}.service"
                ];
              After =
                [
                  "${stackRedis}.service"
                  "${stackDb}.service"
                ]
                ++ optionals cfg.enableTika [
                  "${stackTika}.service"
                  "${stackGotenberg}.service"
                ];
            };

            # FIXME(paperless): widget authentication error
            # homepage-ext = {
            #   widget = mkDefault {
            #     type = "paperlessngx";
            #   };
            # };

            containerConfig = {
              image = "ghcr.io/paperless-ngx/paperless-ngx:${cfg.imageVersion}";
              pod = "${stack}.pod";

              # s6-overlay requires running as PID 1; Podman runInit/catatonit breaks s6-overlay-suexec
              runInit = false;

              # Dockerfile HEALTHCHECK "curl -fs -S -L --max-time 2 http://localhost:8000"
              healthCmd = "curl -fsS -o /dev/null --connect-timeout 2 --max-time 3 --noproxy '*' http://127.0.0.1:${appCfg.meta.port}${appCfg.meta.healthPath}";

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
                  PAPERLESS_DBNAME = stack;
                  PAPERLESS_DBUSER = dbUser;
                  PAPERLESS_DBPASS_FILE = "/run/secrets/db_password";
                  PAPERLESS_SECRET_KEY_FILE = "/run/secrets/secret_key";
                  PAPERLESS_URL = appCfg.meta.externalUrl;
                  # Allow Gatus/internal probes hitting meta.internalHost alongside external and loopback hosts
                  PAPERLESS_ALLOWED_HOSTS = concatStringsSep "," (unique [
                    appCfg.meta.externalHost
                    appCfg.meta.internalHost
                    "localhost"
                    "127.0.0.1"
                  ]);
                  PAPERLESS_TIME_ZONE = config.time.timeZone or "UTC";
                  # Required for paperless-ngx s6 init-wait-for-db (runs `pg_isready -U <user>` without -d;
                  # libpq falls back to PGDATABASE, avoiding spurious FATAL: database "<dbUser>" does not exist).
                  PGDATABASE = stack;
                  PAPERLESS_FILENAME_FORMAT = "{{created_year}}/{{correspondent}}/{{title}}";
                }
                // optionalAttrs cfg.adminProvisioning.enable {
                  PAPERLESS_ADMIN_USER = cfg.adminProvisioning.adminUser.userName;
                  PAPERLESS_ADMIN_MAIL = cfg.adminProvisioning.adminUser.email;
                  PAPERLESS_ADMIN_PASSWORD_FILE = "/run/secrets/admin_password";
                }
                // optionalAttrs cfg.enableTika {
                  PAPERLESS_TIKA_ENABLED = "1";
                  PAPERLESS_TIKA_ENDPOINT = "http://${stackTika}:9998";
                  PAPERLESS_TIKA_GOTENBERG_ENDPOINT = "http://${stackGotenberg}:3000";
                }
                // cfg.extraEnv;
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

              healthCmd = "valkey-cli ping || exit 1";
              healthInterval = "20s";

              # Ephemeral container storage (no /data mount); disable RDB saves and silence routine logs
              exec = ''valkey-server --bind 127.0.0.1 --save "" --appendonly no --loglevel warning'';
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
              image = "docker.io/postgres:${cfg.imageVersionPostgres}";
              pod = "${stack}.pod";

              healthCmd = "pg_isready -d ${stack} -U ${dbUser}";
              healthInterval = "20s";

              volumes = [
                "${dataDir}/db:/var/lib/postgresql:rw,U"
              ];

              environments = {
                POSTGRES_DB = stack;
                POSTGRES_USER = dbUser;
                POSTGRES_PASSWORD_FILE = "/run/secrets/db_password";
              };
            };
          };
        }
        // optionalAttrs cfg.enableTika {
          ${stackTika} = {
            meta = {
              parent = stack;
              displayName = "${stackMeta.displayName} Tika";
              description = "Apache Tika for ${stackMeta.displayName}";
            };

            containerConfig = {
              image = "docker.io/apache/tika:${cfg.imageVersionTika}";
              pod = "${stack}.pod";

              healthCmd = null;
            };
          };

          ${stackGotenberg} = {
            meta = {
              parent = stack;
              displayName = "${stackMeta.displayName} Gotenberg";
              description = "Gotenberg PDF converter for ${stackMeta.displayName}";
            };

            containerConfig = {
              image = "docker.io/gotenberg/gotenberg:${cfg.imageVersionGotenberg}";
              pod = "${stack}.pod";

              healthCmd = "curl -fsS -o /dev/null --connect-timeout 2 --max-time 3 --noproxy '*' http://127.0.0.1:3000/health";
              healthInterval = "60s";

              exec = "gotenberg --chromium-disable-javascript=true --chromium-allow-list=^file:///tmp/.*";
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

            unitConfig = {
              Wants = ["podman-user-wait-network-online.service"];
              After = ["podman-user-wait-network-online.service"];
            };

            stack-secrets = {
              "ftp_password" = {
                source = cfg.ftp.ftpPassword;
                type = "env";
                target = "FTP_PASS";
              };
            };

            containerConfig = {
              image = "docker.io/garethflowers/ftp-server:${cfg.imageVersionFtp}";

              # Inject catatonit as PID 1 so vsftpd does not adopt orphaned healthcheck processes
              runInit = true;

              userns = "keep-id";
              user = "0:0";

              podmanArgs = [
                "--passwd-entry=${ftpUser}:x:${toString hmUser.uid}:${toString hmUser.gid}::/home/${ftpUser}:/bin/sh"
              ];

              # Dockerfile HEALTHCHECK "HEALTHCHECK &{["CMD-SHELL" "netstat -lnt | grep :21 || exit 1"]"
              # This healthCmd generates log spam and processfork churn
              # healthCmd = "echo QUIT | nc -w 3 127.0.0.1 21 | grep -q '^220'";
              healthCmd = "netstat -lnt | grep -q ':21 '";

              volumes = [
                "${mediaDir}/consume:/home/${ftpUser}:rw"
              ];

              publishPorts = [
                "${cfg.ftp.port}:21"
                "${cfg.ftp.passivePorts}:${cfg.ftp.passivePorts}"
              ];

              environments =
                {
                  FTP_USER = ftpUser;
                  UID = toString hmUser.uid;
                  GID = toString hmUser.gid;
                }
                // optionalAttrs (cfg.ftp.publicIP != null) {
                  PUBLIC_IP = cfg.ftp.publicIP;
                };
            };
          };
        };
    };
  };
}
