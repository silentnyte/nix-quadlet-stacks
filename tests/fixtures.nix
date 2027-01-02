# Single source of truth for inert stack secrets and required configuration options.
# Shared by `tests/ci.nix`, `tests/ci-oidc.nix`, and `tests/vm/` integration tests.
# NEVER use these values in a real deployment.
{
  lib,
  pkgs,
  dummySecretFile,
  dummyClientSecretHashFile,
  dummyRsaKeyFile,
  dummySecrets,
  ...
}: {
  # Required per-stack secret/config wiring (merged over `{ enable = true; }`).
  stacks = {
    alertmanager = {
      ntfy = {
        enable = lib.mkDefault true;
        # alertmanager-ntfy loads `token` as a YAML config overlay via `--configs ...,/run/secrets/ntfy_auth.yml`.
        token = "${pkgs.writeText "dummy-alertmanager-ntfy-auth.yml" "ntfy:\n  auth:\n    token: dummy\n"}";
      };
    };

    alloy = {
      openobserveToken = dummySecretFile;
    };

    authelia = dummySecrets [
      "jwtSecret"
      "sessionSecret"
      "encryptionKey"
    ];

    crowdsec = {
      agentPassword = dummySecretFile;
      dashboardReader.password = dummySecretFile;
      traefikBouncer.key = dummySecretFile;
    };

    dynacat = {
      authSecret = dummySecretFile;
    };

    esphome = {
      adminPassword = dummySecretFile;
    };

    forgejo =
      {
        adminProvisioning.adminPassword = dummySecretFile;
      }
      // dummySecrets [
        "jwtSecret"
        "lfsJwtSecret"
        "secretKey"
        "internalToken"
        "dbPassword"
      ];

    forgejo-runner = {
      uuid = "${pkgs.writeText "dummy-runner-uuid" "00000000-0000-4000-8000-000000000001"}";
      token = dummySecretFile;
    };

    frpc = {
      serverAddr = "127.0.0.1";
      token = dummySecretFile;
    };

    frps = {
      token = dummySecretFile;
    };

    grafana = {
      adminPassword = dummySecretFile;
    };

    immich = {
      dbPassword = dummySecretFile;
    };

    lldap = dummySecrets [
      "adminPassword"
      "jwtSecret"
      "keySeed"
    ];

    ntfy = {
      ntfyAlertToken = dummySecretFile;
      # Must match `user:token[:label]` where token is `tk_` + 29 lowercase alphanumeric chars (32 total).
      ntfyAuthTokens = "${pkgs.writeText "dummy-ntfy-tokens" "alert_publisher:tk_0123456789abcdefghijklmnopqrs:ci"}";
      # Must include regular user `alert_publisher` to match `NTFY_AUTH_ACCESS` in `ntfy/default.nix`.
      ntfyAuthUsers = "${pkgs.writeText "dummy-ntfy-users" "alert_publisher:$2a$10$N9qo8uLOickgx2ZMRZoMyeIjZAgcfl7p92ldGxad68LJZdL17lhWy:user"}";
    };

    openobserve = {
      # OpenObserve v1.3+ enforces complexity on ZO_ROOT_USER_PASSWORD (upper, lower, digit, special).
      adminPassword = "${pkgs.writeText "dummy-o2-password" "DummyPass1!"}";
      adminPasswordBase64 = dummySecretFile;
    };

    otelcol-contrib = {
      openobserveToken = dummySecretFile;
    };

    pangolin = {
      dbPassword = dummySecretFile;
      serverSecret = dummySecretFile;
      dbConnection = "${pkgs.writeText "dummy-pangolin-db-url" "postgres://pangolin_db_user:dummy@127.0.0.1:5432/pangolin"}";
      domains = [
        {
          baseDomain = "example.com";
        }
      ];
    };

    pangolin-cli = {
      pangolinEndpoint = "${pkgs.writeText "dummy-pangolin-endpoint" "https://pangolin.example.com"}";
      clientId = dummySecretFile;
      clientSecret = dummySecretFile;
    };

    pangolin-newt = dummySecrets [
      "pangolinEndpoint"
      "newtId"
      "newtSecret"
    ];

    paperless = {
      secretKey = dummySecretFile;
      dbPassword = dummySecretFile;
      adminProvisioning.adminPassword = dummySecretFile;
    };

    syncstorage-rs = {
      masterSecret = dummySecretFile;
      databaseUrl = "${pkgs.writeText "dummy-sync-db-url" "postgres://syncstorage-rs_db_user:dummy@127.0.0.1:5432/syncstorage-rs"}";
      dbPassword = dummySecretFile;
    };

    test = {
      dbPassword = dummySecretFile;
      secretEnv = "${pkgs.writeText "dummy-secret-env" "EDCBA"}";
    };

    traefik = {
      domain = lib.mkDefault "example.com";
      cfDnsApiToken = dummySecretFile;
    };

    vaultwarden = {
      adminToken = dummySecretFile;
    };

    wireguard = {
      privateKey = dummySecretFile;
      wgAddress = "192.0.2.1/32";
    };
  };

  # Required per-stack OIDC secret wiring (merged over `{ oidc.enable = true; }`).
  oidc = {
    authelia.oidc = {
      hmacSecret = dummySecretFile;
      jwksRsaKey = dummyRsaKeyFile;
      defaultClientSecret = dummySecretFile;
      defaultClientSecretHash = dummyClientSecretHashFile;
    };

    forgejo.oidc = {
      clientSecret = dummySecretFile;
      clientSecretHash = dummyClientSecretHashFile;
    };

    frpc.oidc = {
      clientSecret = dummySecretFile;
      clientSecretHash = dummyClientSecretHashFile;
    };

    grafana.oidc = {
      clientSecret = dummySecretFile;
      clientSecretHash = dummyClientSecretHashFile;
    };

    homepage.oidc = {
      authSecret = dummySecretFile;
    };

    jellyfin.oidc = {
      clientSecret = dummySecretFile;
      clientSecretHash = dummyClientSecretHashFile;
    };

    node-red.oidc = {
      clientSecret = dummySecretFile;
      clientSecretHash = dummyClientSecretHashFile;
    };

    vaultwarden.oidc = {
      clientSecret = dummySecretFile;
      clientSecretHash = dummyClientSecretHashFile;
    };
  };
}
