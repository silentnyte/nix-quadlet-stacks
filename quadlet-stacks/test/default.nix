{
  config,
  lib,
  pkgs,
  stackCommon,
  mkSettingsOption,
  ...
}:
with lib; let
  stack = "test";

  # Versioned test base images (tracked monthly by Renovate)
  # renovate: datasource=docker depName=lscr.io/linuxserver/baseimage-alpine
  imageLSIOVersion = "3.20";

  # renovate: datasource=docker depName=docker.io/library/ubuntu
  imageUbuntuVersion = "24.04";

  # Floating distro base images (no numeric semver tags to pin)
  imageSlim = "docker.io/library/debian:stable-slim";
  imageRedhat = "registry.access.redhat.com/ubi9/ubi-minimal:latest";
  imageDistroless = "gcr.io/distroless/static-debian12:latest";

  # Apply naming format
  namelsio = "${stack}-lsio";
  podlsio = "${stack}-lsio-pod";
  namealpine = "${stack}-alpine";
  podalpine = "${stack}-alpine-pod";
  nameslim = "${stack}-slim";
  podslim = "${stack}-slim-pod";
  nameubuntu = "${stack}-ubuntu";
  podubuntu = "${stack}-ubuntu-pod";
  nameredhat = "${stack}-redhat";
  podredhat = "${stack}-redhat-pod";
  namedistroless = "${stack}-distroless";
  poddistroless = "${stack}-distroless-pod";
  poddb1 = "${stack}-db1-pod";
  poddb2 = "${stack}-db2-pod";
  podredis = "${stack}-redis-pod";

  stackMeta = {
    displayName = "Test Stack";
    group = "System";
    description = "Provides a testing environment for stacks";
  };

  cfg = config.hmStacks.${stack};
  dataDir = "${stackCommon.stacksDataDir}/${stack}";
  yaml = pkgs.formats.yaml {};
  busyboxStatic = pkgs.pkgsStatic.busybox;

  # Helper function to generate a unique test-config.xml per container directory
  mkTestXml = containerName:
    pkgs.writeText "test-${containerName}-config.xml" ''
      <?xml version="1.0" encoding="utf-8"?>
      <TestConfiguration xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance">
        <StackName>${stack}</StackName>
        <ContainerName>${containerName}</ContainerName>
        <DataDir>${dataDir}/${containerName}</DataDir>
      </TestConfiguration>
    '';

  checkEnvScript = pkgs.writeScript "check-env" ''
    #!/bin/sh
    set -e
    CONTAINER_NAME="''${1:-unknown}"
    LOG_FILE="/data/test_results.log"

    log_msg() {
        echo "$1" | tee -a "$LOG_FILE"
    }

    echo "=== Starting Environment Check for $CONTAINER_NAME ===" > "$LOG_FILE"
    log_msg "Date: $(date)"
    log_msg "Timezone: $(date +%Z) $(date +%z)"
    log_msg "Container User: $(id)"
    log_msg "UID: $(id -u), GID: $(id -g)"
    log_msg "---------------------------------"

    # 1. Create unique file in data dir
    log_msg "[*] Creating /data/''${CONTAINER_NAME}_test.txt"
    if date > "/data/''${CONTAINER_NAME}_test.txt"; then
        log_msg "  [PASS] File created successfully"
    else
        log_msg "  [FAIL] FAILED to create file in /data"
        exit 1
    fi

    # 2. Test directory creation and sub-file creation (tests recursive permissions / umask)
    log_msg "[*] Creating /data/sub_test_''${CONTAINER_NAME}/nested.txt"
    if mkdir -p "/data/sub_test_''${CONTAINER_NAME}" && date > "/data/sub_test_''${CONTAINER_NAME}/nested.txt"; then
        log_msg "  [PASS] Subdirectory and nested file created successfully"
    else
        log_msg "  [FAIL] FAILED to create subdirectory/nested file in /data"
    fi

    # 3. If mounted, create unique file in pod dir (shared pod storage test)
    if [ -d "/pod/data" ]; then
        log_msg "[*] Creating /pod/data/''${CONTAINER_NAME}_pod_test.txt"
        if date > "/pod/data/''${CONTAINER_NAME}_pod_test.txt"; then
            log_msg "  [PASS] Pod file created"
        else
            log_msg "  [FAIL] FAILED to create file in /pod/data"
        fi
    fi

    # 4. Check ownership and permissions of the created files
    log_msg "[*] Checking ownership of created test files:"
    ls -lan "/data/''${CONTAINER_NAME}_test.txt" | tee -a "$LOG_FILE"
    if [ -d "/data/sub_test_''${CONTAINER_NAME}" ]; then
        ls -land "/data/sub_test_''${CONTAINER_NAME}" | tee -a "$LOG_FILE"
    fi

    # 5. Check read access for files/mounts
    log_msg "[*] Checking read access to external mounts:"

    for path in \
        /var/log/journal \
        /run/systemd/journal \
        /etc/machine-id \
        /config/config.yml \
        /pod/config/config.yml \
        /run/secrets/db_password \
        /config/secrets/db_password \
        /pod/config/secrets/db_password \
        /data/test-config.xml; do

        if [ -e "$path" ]; then
            if [ -r "$path" ]; then
                log_msg "  [PASS] Can read $path"
                ls -land "$path" | tee -a "$LOG_FILE"
            else
                log_msg "  [FAIL] Cannot read $path (exists but permission denied)"
            fi
        else
            log_msg "  [SKIP] $path does not exist in container"
        fi
    done

    # 6. Check environment variable SECRET_ENV
    log_msg "[*] Checking environment variable SECRET_ENV"
    if [ -n "$SECRET_ENV" ]; then
        log_msg "  [PASS] SECRET_ENV is set ($SECRET_ENV)"
    else
        log_msg "  [FAIL] SECRET_ENV is empty or unset"
    fi

    log_msg "---------------------------------"
    log_msg "=== Environment Check Complete for $CONTAINER_NAME ==="
    log_msg "[*] Keeping container alive for inspection..."
    sleep infinity
  '';

  seedDbScript = pkgs.writeScript "seed-db" ''
    #!/bin/sh
    set -e
    echo "=== Seeding Database ==="
    # Wait for postgres to be ready
    until psql -h localhost -U "$POSTGRES_USER" -d "$POSTGRES_DB" -c '\q' 2>/dev/null; do
      echo "Waiting for Postgres..."
      sleep 1
    done

    psql -h localhost -U "$POSTGRES_USER" -d "$POSTGRES_DB" -c "ALTER SYSTEM SET password_encryption TO 'scram-sha-256';"
    psql -h localhost -U "$POSTGRES_USER" -d "$POSTGRES_DB" <<EOF
    CREATE TABLE IF NOT EXISTS test_table (
        id SERIAL PRIMARY KEY,
        name TEXT NOT NULL,
        created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
    );
    INSERT INTO test_table (name) VALUES ('test_data_1'), ('test_data_2') ON CONFLICT DO NOTHING;
    EOF
    echo "Database seeded successfully"
  '';

  # Helper to generate ExecStartPre for test containers.
  # Only handles test-script deployment (cp/chmod). Directory creation for all
  # volume host paths is handled automatically by stack-defaults.nix:
  #   - pod volumes   → unitConfig.ExecStartPre on the pod service
  #   - container dirs → serviceConfig.ExecStartPre on each container service
  # extraDirs is still needed for sub-directories that aren't direct volume mount
  # points (e.g. ${dataDir}/test-db-pod/db is a subdir of the mounted ${dataDir}/test-db-pod).
  mkExecStartPre = {
    containerName,
    extraDirs ? [],
    seedScript ? null,
  }:
    (map (d: "${pkgs.coreutils}/bin/mkdir -p ${dataDir}/${containerName}/${d}") extraDirs)
    ++ [
      "${pkgs.coreutils}/bin/cp -f ${mkTestXml containerName} ${dataDir}/${containerName}/test-config.xml"
      "${pkgs.coreutils}/bin/chmod 644 ${dataDir}/${containerName}/test-config.xml"
      "${pkgs.coreutils}/bin/cp -f ${checkEnvScript} ${dataDir}/${containerName}/check-env"
      "${pkgs.coreutils}/bin/chmod 755 ${dataDir}/${containerName}/check-env"
    ]
    ++ (optional (seedScript != null) "${pkgs.coreutils}/bin/cp -f ${seedScript} ${dataDir}/${containerName}/seed-db")
    ++ (optional (seedScript != null) "${pkgs.coreutils}/bin/chmod 755 ${dataDir}/${containerName}/seed-db");
in {
  options.hmStacks.${stack} = {
    enable = mkEnableOption stackMeta.displayName;

    settings = mkSettingsOption {
      format = yaml;
      fileName = "config.yml";
      default = {enabled = true;};
      description = ''
        Structured configuration settings for ${stackMeta.displayName}.
        Serialized to YAML and provided to the container. Override with a custom path to supply an external file.
      '';
    };

    dbPassword = mkOption {
      type = types.path;
      description = "Path to the sops-managed database password secret file.";
    };

    secretEnv = mkOption {
      type = types.path;
      description = "Path to the sops-managed environment secret file.";
    };
  };

  config = mkIf cfg.enable {
    virtualisation.quadlet = {
      pods = {
        "${stack}" = {
          podConfig = {
            userns = "keep-id";
            volumes = [
              "${dataDir}/pod:/pod/data:rw"
              "${cfg.settings}:/pod/config/config.yml:ro"
              "${cfg.dbPassword}:/pod/config/secrets/db_password:ro"
              "/var/log/journal:/var/log/journal:ro"
              "/run/systemd/journal:/run/systemd/journal:ro"
              "/etc/machine-id:/etc/machine-id:ro"
            ];

            publishPorts = [
              "5432:5432"
              "6379:6379"
            ];
          };
        };
      };

      containers = {
        # 1. LinuxServer Baseimage
        "${namelsio}" = {
          stack-secrets = {
            "db_password" = {source = cfg.dbPassword;};
            "secret_env" = {
              source = cfg.secretEnv;
              type = "env";
              target = "SECRET_ENV";
            };
          };

          containerConfig = {
            image = mkDefault "lscr.io/linuxserver/baseimage-alpine:${imageLSIOVersion}";
            volumes = [
              "${dataDir}/${namelsio}:/data:rw"
              "${cfg.settings}:/config/config.yml:ro"
              "${cfg.dbPassword}:/config/secrets/db_password:ro"
              "/var/log/journal:/var/log/journal:ro"
              "/run/systemd/journal:/run/systemd/journal:ro"
              "/etc/machine-id:/etc/machine-id:ro"
            ];
            environments = {
              PUID = toString stackCommon.uid;
              PGID = toString stackCommon.gid;
            };
            exec = "sh -c '/data/check-env ${namelsio}'";
          };
          serviceConfig.ExecStartPre = mkExecStartPre {containerName = namelsio;};
        };

        "${podlsio}" = {
          stack-secrets = {
            "db_password" = {source = cfg.dbPassword;};
            "secret_env" = {
              source = cfg.secretEnv;
              type = "env";
              target = "SECRET_ENV";
            };
          };

          containerConfig = {
            image = mkDefault "lscr.io/linuxserver/baseimage-alpine:${imageLSIOVersion}";
            pod = "${stack}.pod";
            user = stackCommon.uidGid;
            volumes = [
              "${dataDir}/${podlsio}:/data:rw"
              "${cfg.settings}:/config/config.yml:ro"
              "${cfg.dbPassword}:/config/secrets/db_password:ro"
            ];
            environments = {
              PUID = toString stackCommon.uid;
              PGID = toString stackCommon.gid;
            };
            exec = "sh -c '/data/check-env ${podlsio}'";
          };
          serviceConfig.ExecStartPre = mkExecStartPre {containerName = podlsio;};
        };

        # 2. Alpine Baseimage
        "${namealpine}" = {
          stack-secrets = {
            "db_password" = {source = cfg.dbPassword;};
            "secret_env" = {
              source = cfg.secretEnv;
              type = "env";
              target = "SECRET_ENV";
            };
          };

          containerConfig = {
            image = mkDefault stackCommon.images.alpine;
            userns = "keep-id";
            user = stackCommon.uidGid;
            volumes = [
              "${pkgs.tzdata}/share/zoneinfo:/usr/share/zoneinfo:ro"
              "${dataDir}/${namealpine}:/data:rw"
              "${cfg.settings}:/config/config.yml:ro"
              "${cfg.dbPassword}:/config/secrets/db_password:ro"
              "/var/log/journal:/var/log/journal:ro"
              "/run/systemd/journal:/run/systemd/journal:ro"
              "/etc/machine-id:/etc/machine-id:ro"
            ];
            exec = "sh -c '/data/check-env ${namealpine}'";
          };
          serviceConfig.ExecStartPre = mkExecStartPre {containerName = namealpine;};
        };

        "${podalpine}" = {
          stack-secrets = {
            "db_password" = {source = cfg.dbPassword;};
            "secret_env" = {
              source = cfg.secretEnv;
              type = "env";
              target = "SECRET_ENV";
            };
          };

          containerConfig = {
            image = mkDefault stackCommon.images.alpine;
            pod = "${stack}.pod";
            user = stackCommon.uidGid;
            volumes = [
              "${pkgs.tzdata}/share/zoneinfo:/usr/share/zoneinfo:ro"
              "${dataDir}/${podalpine}:/data:rw"
              "${cfg.settings}:/config/config.yml:ro"
              "${cfg.dbPassword}:/config/secrets/db_password:ro"
            ];
            exec = "sh -c '/data/check-env ${podalpine}'";
          };
          serviceConfig.ExecStartPre = mkExecStartPre {containerName = podalpine;};
        };

        # 3. Debian Slim Baseimage
        "${nameslim}" = {
          stack-secrets = {
            "db_password" = {source = cfg.dbPassword;};
            "secret_env" = {
              source = cfg.secretEnv;
              type = "env";
              target = "SECRET_ENV";
            };
          };

          containerConfig = {
            image = mkDefault imageSlim;
            userns = "keep-id";
            user = stackCommon.uidGid;
            volumes = [
              "${dataDir}/${nameslim}:/data:rw"
              "${cfg.settings}:/config/config.yml:ro"
              "${cfg.dbPassword}:/config/secrets/db_password:ro"
              "/var/log/journal:/var/log/journal:ro"
              "/run/systemd/journal:/run/systemd/journal:ro"
              "/etc/machine-id:/etc/machine-id:ro"
            ];
            environments = {
              PUID = toString stackCommon.uid;
              PGID = toString stackCommon.gid;
            };
            exec = "sh -c '/data/check-env ${nameslim}'";
          };
          serviceConfig.ExecStartPre = mkExecStartPre {containerName = nameslim;};
        };

        "${podslim}" = {
          stack-secrets = {
            "db_password" = {source = cfg.dbPassword;};
            "secret_env" = {
              source = cfg.secretEnv;
              type = "env";
              target = "SECRET_ENV";
            };
          };

          containerConfig = {
            image = mkDefault imageSlim;
            pod = "${stack}.pod";
            user = stackCommon.uidGid;
            volumes = [
              "${dataDir}/${podslim}:/data:rw"
              "${cfg.settings}:/config/config.yml:ro"
              "${cfg.dbPassword}:/config/secrets/db_password:ro"
            ];
            environments = {
              PUID = toString stackCommon.uid;
              PGID = toString stackCommon.gid;
            };
            exec = "sh -c '/data/check-env ${podslim}'";
          };
          serviceConfig.ExecStartPre = mkExecStartPre {containerName = podslim;};
        };

        # 4. Ubuntu Baseimage
        "${nameubuntu}" = {
          stack-secrets = {
            "db_password" = {source = cfg.dbPassword;};
            "secret_env" = {
              source = cfg.secretEnv;
              type = "env";
              target = "SECRET_ENV";
            };
          };

          containerConfig = {
            image = mkDefault "docker.io/library/ubuntu:${imageUbuntuVersion}";
            userns = "keep-id";
            user = stackCommon.uidGid;
            volumes = [
              "${pkgs.tzdata}/share/zoneinfo:/usr/share/zoneinfo:ro"
              "${dataDir}/${nameubuntu}:/data:rw"
              "${cfg.settings}:/config/config.yml:ro"
              "${cfg.dbPassword}:/config/secrets/db_password:ro"
              "/var/log/journal:/var/log/journal:ro"
              "/run/systemd/journal:/run/systemd/journal:ro"
              "/etc/machine-id:/etc/machine-id:ro"
            ];
            environments = {
              PUID = toString stackCommon.uid;
              PGID = toString stackCommon.gid;
            };
            exec = "sh -c '/data/check-env ${nameubuntu}'";
          };
          serviceConfig.ExecStartPre = mkExecStartPre {containerName = nameubuntu;};
        };

        "${podubuntu}" = {
          stack-secrets = {
            "db_password" = {source = cfg.dbPassword;};
            "secret_env" = {
              source = cfg.secretEnv;
              type = "env";
              target = "SECRET_ENV";
            };
          };

          containerConfig = {
            image = mkDefault "docker.io/library/ubuntu:${imageUbuntuVersion}";
            pod = "${stack}.pod";
            user = stackCommon.uidGid;
            volumes = [
              "${pkgs.tzdata}/share/zoneinfo:/usr/share/zoneinfo:ro"
              "${dataDir}/${podubuntu}:/data:rw"
              "${cfg.settings}:/config/config.yml:ro"
              "${cfg.dbPassword}:/config/secrets/db_password:ro"
            ];
            environments = {
              PUID = toString stackCommon.uid;
              PGID = toString stackCommon.gid;
            };
            exec = "sh -c '/data/check-env ${podubuntu}'";
          };
          serviceConfig.ExecStartPre = mkExecStartPre {containerName = podubuntu;};
        };

        # 5. Red Hat UBI-Minimal Baseimage
        "${nameredhat}" = {
          stack-secrets = {
            "db_password" = {source = cfg.dbPassword;};
            "secret_env" = {
              source = cfg.secretEnv;
              type = "env";
              target = "SECRET_ENV";
            };
          };

          containerConfig = {
            image = mkDefault imageRedhat;
            userns = "keep-id";
            user = stackCommon.uidGid;
            volumes = [
              "${pkgs.tzdata}/share/zoneinfo:/usr/share/zoneinfo:ro"
              "${dataDir}/${nameredhat}:/data:rw"
              "${cfg.settings}:/config/config.yml:ro"
              "${cfg.dbPassword}:/config/secrets/db_password:ro"
              "/var/log/journal:/var/log/journal:ro"
              "/run/systemd/journal:/run/systemd/journal:ro"
              "/etc/machine-id:/etc/machine-id:ro"
            ];
            exec = "sh -c '/data/check-env ${nameredhat}'";
          };
          serviceConfig.ExecStartPre = mkExecStartPre {containerName = nameredhat;};
        };

        "${podredhat}" = {
          stack-secrets = {
            "db_password" = {source = cfg.dbPassword;};
            "secret_env" = {
              source = cfg.secretEnv;
              type = "env";
              target = "SECRET_ENV";
            };
          };

          containerConfig = {
            image = mkDefault imageRedhat;
            pod = "${stack}.pod";
            user = stackCommon.uidGid;
            volumes = [
              "${pkgs.tzdata}/share/zoneinfo:/usr/share/zoneinfo:ro"
              "${dataDir}/${podredhat}:/data:rw"
              "${cfg.settings}:/config/config.yml:ro"
              "${cfg.dbPassword}:/config/secrets/db_password:ro"
            ];
            exec = "sh -c '/data/check-env ${podredhat}'";
          };
          serviceConfig.ExecStartPre = mkExecStartPre {containerName = podredhat;};
        };

        # 6. Distroless Baseimage
        "${namedistroless}" = {
          stack-secrets = {
            "db_password" = {source = cfg.dbPassword;};
            "secret_env" = {
              source = cfg.secretEnv;
              type = "env";
              target = "SECRET_ENV";
            };
          };

          containerConfig = {
            image = mkDefault imageDistroless;
            userns = "keep-id";
            # Required for Busybox to work with (userns = "keep-id");
            user = stackCommon.uidGid;
            volumes = [
              "${busyboxStatic}/bin:/busybox:ro"
              # Required for Busybox to work with (userns = "keep-id");
              "${pkgs.writeText "passwd" "vops:x:${stackCommon.uidGid}:vops:/home/vops:/bin/sh"}:/etc/passwd:ro"
              "${dataDir}/${namedistroless}:/data:rw"
              "${cfg.settings}:/config/config.yml:ro"
              "${cfg.dbPassword}:/config/secrets/db_password:ro"
              "/var/log/journal:/var/log/journal:ro"
              "/run/systemd/journal:/run/systemd/journal:ro"
              "/etc/machine-id:/etc/machine-id:ro"
            ];
            environments = {
              PATH = "/busybox:/data";
            };
            exec = "/busybox/sh /data/check-env ${namedistroless}";
          };
          serviceConfig.ExecStartPre = mkExecStartPre {containerName = namedistroless;};
        };

        "${poddistroless}" = {
          stack-secrets = {
            "db_password" = {source = cfg.dbPassword;};
            "secret_env" = {
              source = cfg.secretEnv;
              type = "env";
              target = "SECRET_ENV";
            };
          };

          containerConfig = {
            image = mkDefault imageDistroless;
            pod = "${stack}.pod";
            # Required for Busybox to work with (userns = "keep-id");
            user = stackCommon.uidGid;
            volumes = [
              "${busyboxStatic}/bin:/busybox:ro"
              # Required for Busybox to work with (userns = "keep-id");
              "${pkgs.writeText "passwd" "vops:x:${stackCommon.uidGid}:vops:/home/vops:/bin/sh"}:/etc/passwd:ro"
              "${dataDir}/${poddistroless}:/data:rw"
              "${cfg.settings}:/config/config.yml:ro"
              "${cfg.dbPassword}:/config/secrets/db_password:ro"
            ];
            environments = {
              PATH = "/busybox:/data";
            };
            exec = "/busybox/sh /data/check-env ${poddistroless}";
          };
          serviceConfig.ExecStartPre = mkExecStartPre {containerName = poddistroless;};
        };

        # 7. Database (Postgres)
        "${poddb1}" = {
          stack-secrets = {
            "db_password" = {source = cfg.dbPassword;};
            "secret_env" = {
              source = cfg.secretEnv;
              type = "env";
              target = "SECRET_ENV";
            };
          };

          containerConfig = {
            image = mkDefault stackCommon.images.postgres;
            pod = "${stack}.pod";
            volumes = [
              "${dataDir}/${poddb1}:/data:rw,U"
              "${dataDir}/${poddb1}/db:/var/lib/postgresql:rw,U"
              "${cfg.settings}:/config/config.yml:ro"
              "${cfg.dbPassword}:/config/secrets/db_password:ro"
            ];
            environments = {
              POSTGRES_DB = stack;
              POSTGRES_USER = "${stack}_db_user";
              POSTGRES_PASSWORD_FILE = "/run/secrets/db_password";
              POSTGRES_HOST_AUTH_METHOD = "trust";
            };
          };
          serviceConfig.ExecStartPre = mkExecStartPre {
            containerName = poddb1;
            extraDirs = ["db"];
          };
        };

        "${poddb2}" = {
          unitConfig = {
            Requires = "${poddb1}.service";
            After = "${poddb1}.service";
          };
          stack-secrets = {
            "db_password" = {source = cfg.dbPassword;};
            "secret_env" = {
              source = cfg.secretEnv;
              type = "env";
              target = "SECRET_ENV";
            };
          };

          containerConfig = {
            image = mkDefault stackCommon.images.postgres;
            pod = "${stack}.pod";
            volumes = [
              "${dataDir}/${poddb2}:/data:rw,U"
              "${dataDir}/${poddb2}/db:/var/lib/postgresql:rw,U"
              "${cfg.settings}:/config/config.yml:ro"
              "${cfg.dbPassword}:/config/secrets/db_password:ro"
            ];
            environments = {
              POSTGRES_DB = stack;
              POSTGRES_USER = "${stack}_db_user";
              POSTGRES_PASSWORD_FILE = "/run/secrets/db_password";
              POSTGRES_HOST_AUTH_METHOD = "trust";
            };
            exec = "sh -c '/data/seed-db && /data/check-env ${poddb2}'";
          };
          serviceConfig.ExecStartPre = mkExecStartPre {
            containerName = poddb2;
            seedScript = seedDbScript;
          };
        };

        # 8. Redis/Valkey
        "${podredis}" = {
          stack-secrets = {
            "db_password" = {source = cfg.dbPassword;};
            "secret_env" = {
              source = cfg.secretEnv;
              type = "env";
              target = "SECRET_ENV";
            };
          };

          containerConfig = {
            image = mkDefault stackCommon.images.valkey;
            pod = "${stack}.pod";
            volumes = [
              "${dataDir}/${podredis}:/data:rw,U"
              "${cfg.settings}:/config/config.yml:ro"
              "${cfg.dbPassword}:/config/secrets/db_password:ro"
            ];
            exec = "sh -c '/data/check-env ${podredis}'";
          };
          serviceConfig.ExecStartPre = mkExecStartPre {containerName = podredis;};
        };
      };
    };
  };
}
