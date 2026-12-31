# Single source of truth for inert stack secrets and required configuration options.
# Shared by `tests/ci.nix`, `tests/ci-oidc.nix`, and `tests/vm/` integration tests.
# NEVER use these values in a real deployment.
{
  lib,
  pkgs,
  dummySecretFile,
  dummyClientSecretHashFile,
  dummyRsaKeyFile,
  dummyUserFile,
  dummySecrets,
  ...
}: {
  # Required per-stack secret/config wiring (merged over `{ enable = true; }`).
  stacks = {
    alertmanager = {
      settings = {};
      ntfy = {
        enable = lib.mkDefault true;
        token = dummySecretFile;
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
      agentUsername = dummyUserFile;
      agentPassword = dummySecretFile;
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
      uuid = dummySecretFile;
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

    ntfy = dummySecrets [
      "ntfyAlertToken"
      "ntfyAuthTokens"
      "ntfyAuthUsers"
    ];

    openobserve = dummySecrets [
      "adminPassword"
      "adminPasswordBase64"
    ];

    otelcol-contrib = {
      openobserveToken = dummySecretFile;
    };

    pangolin = {
      dbPassword = dummySecretFile;
      serverSecret = "dummy-secret";
      dbConnection = "postgres://dummy:dummy@127.0.0.1:5432/pangolin";
    };

    pangolin-cli = dummySecrets [
      "pangolinEndpoint"
      "clientId"
      "clientSecret"
    ];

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
      databaseUrl = dummySecretFile;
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
