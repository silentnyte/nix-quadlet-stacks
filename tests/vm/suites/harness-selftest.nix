# Self-asserting negative test suite for the VM integration test harness (`harness-selftest`).
# Spawns minimal containers targeting every VM check failure mode in one run and asserts that
# `check.sh` catches ALL 7 expected failures (exits 0 iff all 7 are caught; exits 1 if any check breaks):
#   1. fail-backup-sqlite   - healthy container creates 0600 file owned by subuid (host backup unreadable)
#   2. fail-backup-postgres - healthy Postgres with wrong `backup-ext.user` (pg_dumpall fails)
#   3. fail-volume-eacces   - missing `keep-id` + `:rw,U` on startup write (EACCES)
#   4. fail-secret-perm     - `stack-secrets` mounted root-only 0400 (unreadable by keep-id user)
#   5. fail-healthcheck     - failing `healthCmd` (`Notify=healthy` failure)
#   6. fail-oneshot         - failing systemd user oneshot unit
#   7. fail-http-500        - healthy HTTP server returning 500 on `/health` (strict HTTP probe)
#   8. fail-ownership       - healthy container writes 0644 file owned by host subuid on non-`:U` volume
{
  config,
  lib,
  pkgs,
  dummySecretFile,
  ...
}: let
  stackCommon = config.hmStacks.common;
  dataDir = "${stackCommon.stacksDataDir}/harness-selftest";
in {
  hmStacksTests = {
    memorySize = lib.mkDefault 2048;
    expectedFailures = [
      "fail-backup-sqlite: sqlite backup file"
      "fail-backup-postgres: postgres backup check failed"
      "unit fail-volume-eacces.service not active (running)"
      "unit fail-secret-perm.service not active (running)"
      "unit fail-healthcheck.service not active (running)"
      "fail-oneshot.service"
      "fail-http-500: internal http://127.0.0.1:8080/health returned unexpected HTTP 500"
      "ownership audit: found"
    ];
  };

  systemd.user.services.fail-oneshot = {
    Unit.Description = "Intentional failing oneshot unit for harness self-test";
    Service = {
      Type = "oneshot";
      ExecStart = "${pkgs.coreutils}/bin/false";
    };
    Install.WantedBy = ["default.target"];
  };

  virtualisation.quadlet.containers = {
    # 1. Container stays healthy, but 0600 file owned by host subuid breaks backup-ext readability
    fail-backup-sqlite = {
      backup-ext = {
        type = "sqlite";
        paths = ["${dataDir}/sqlite/secret.db"];
      };
      containerConfig = {
        image = stackCommon.images.alpine;
        user = "1000:1000";
        healthCmd = "test -f /data/secret.db";
        healthInterval = "10s";
        volumes = ["${dataDir}/sqlite:/data:rw,U"];
        exec = "sh -c 'umask 077 && touch /data/secret.db && exec sleep infinity'";
      };
      traefik-ext.enable = false;
    };

    # 2. Healthy Postgres, but `backup-ext.user` does not exist so pg_dumpall fails
    fail-backup-postgres = {
      backup-ext = {
        type = "postgres";
        user = "nonexistent_backup_user";
      };
      stack-secrets."db_password" = {source = dummySecretFile;};
      containerConfig = {
        image = stackCommon.images.postgres;
        healthCmd = "pg_isready -d test -U postgres";
        healthInterval = "10s";
        volumes = ["${dataDir}/pg:/var/lib/postgresql:rw,U"];
        environments = {
          POSTGRES_DB = "test";
          POSTGRES_USER = "postgres";
          POSTGRES_PASSWORD_FILE = "/run/secrets/db_password";
        };
      };
      traefik-ext.enable = false;
    };

    # 3. Missing keep-id and :rw,U causes EACCES on startup write to 0755 host volume
    fail-volume-eacces = {
      serviceConfig = {
        Restart = lib.mkForce "no";
      };
      containerConfig = {
        image = stackCommon.images.alpine;
        user = "1000:1000";
        volumes = ["${dataDir}/eacces:/data:rw"];
        exec = "sh -c 'touch /data/write.txt && exec sleep infinity'";
      };
      traefik-ext.enable = false;
    };

    # 4. Root-owned 0400 secret is unreadable by keep-id user (UID 1000)
    fail-secret-perm = {
      serviceConfig = {
        Restart = lib.mkForce "no";
      };
      stack-secrets."unreadable" = {
        source = dummySecretFile;
        uid = "0";
        gid = "0";
        mode = "0400";
      };
      containerConfig = {
        image = stackCommon.images.alpine;
        userns = "keep-id";
        user = stackCommon.uidGid;
        healthCmd = "test -r /run/secrets/unreadable";
        healthStartupInterval = "2s";
        healthStartupRetries = 2;
        exec = "sleep infinity";
      };
      traefik-ext.enable = false;
    };

    # 5. Failing healthcheck trips Notify=healthy failure
    fail-healthcheck = {
      serviceConfig = {
        Restart = lib.mkForce "no";
      };
      containerConfig = {
        image = stackCommon.images.alpine;
        healthCmd = "false";
        healthStartupInterval = "2s";
        healthStartupRetries = 2;
        exec = "sleep infinity";
      };
      traefik-ext.enable = false;
    };

    # 7. Healthy HTTP listener returning 500 on /health trips strict HTTP status check
    fail-http-500 = {
      meta = {
        port = "8080";
        healthPath = "/health";
      };
      containerConfig = {
        image = stackCommon.images.alpine;
        healthCmd = "nc -z 127.0.0.1 8080";
        healthInterval = "10s";
        exec = ''sh -c 'while true; do printf "HTTP/1.1 500 Internal Server Error\r\nContent-Length: 5\r\nConnection: close\r\n\r\nerror" | nc -l -p 8080 >/dev/null 2>&1; done' '';
      };
      traefik-ext.enable = false;
    };

    # 8. Healthy container writes a world-readable 0644 file owned by host subuid on a non-:U volume
    fail-ownership = {
      containerConfig = {
        image = stackCommon.images.alpine;
        healthCmd = "test -f /data/subuid-drift.txt";
        healthInterval = "10s";
        volumes = ["${dataDir}/ownership:/data:rw"];
        exec = "sh -c 'touch /data/subuid-drift.txt && chown 1000:1000 /data/subuid-drift.txt && exec sleep infinity'";
      };
      traefik-ext.enable = false;
    };
  };
}
