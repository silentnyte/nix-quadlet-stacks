{
  config,
  lib,
  pkgs,
  ...
}: let
  dummySecretFile = "${pkgs.writeText "dummy-secret" "insecure_ci_test_secret_0123456789abcdef"}";
  dummySecrets = names: lib.genAttrs names (_: dummySecretFile);

  # Automatically discover all stack modules under quadlet-stacks/ (ignoring template)
  allDiscoveredStacks =
    lib.filter (name: name != "template" && builtins.pathExists (../quadlet-stacks + "/${name}/default.nix"))
    (builtins.attrNames (builtins.readDir ../quadlet-stacks));

  # Automatically enable all discovered stacks (overrideable with mkDefault)
  autoEnabledStacks = lib.genAttrs allDiscoveredStacks (_: {enable = lib.mkDefault true;});

  # Optional list of stacks to exclude from test assertion during debugging
  excludedStacks = [];
  untestedStacks = lib.filter (name: !(lib.elem name excludedStacks || (config.hmStacks ? ${name} && config.hmStacks.${name}.enable))) allDiscoveredStacks;
in {
  # Guard: fail CI if any stack in quadlet-stacks/ is not evaluated
  assertions = [
    {
      assertion = untestedStacks == [];
      message = "CI coverage failure: The following stacks in quadlet-stacks/ are not enabled in tests/ci.nix: ${lib.concatStringsSep ", " untestedStacks}";
    }
  ];

  home = {
    username = "ci";
    homeDirectory = "/home/ci";
    stateVersion = "26.11";
  };

  # Context normally passed from nix-system-config
  _module.args = {
    inherit dummySecretFile;
    systemInfo = {
      systemName = "ci";
      hostName = "ci";
      hostIP = "127.0.0.1";
      containerSubnet = "10.0.1";
      subdomain = "ci";
      domain = "example.com";
      ipv4Prefix = "10.0";
      ulaPrefix = "fd00:ci";
      wgSubnet = "10.0.100";
      persistStateDir = "/tmp/persist/state";
      persistStorageDir = "/tmp/persist/storage";
      persistMediaDir = "/tmp/persist/media";
      persistBackupDir = "/tmp/persist/backup";
      adminUser = {
        userName = "admin";
        email = "admin@example.com";
      };
    };
    hmUser = {
      userName = "ci";
      uid = 1000;
      gid = 1000;
    };
    osConfig = {
      time.timeZone = "UTC";
      nsModules.nsNodeExporter.enable = false;
    };
    systemsConfig = {
      ci = {
        hostName = "ci";
        hostIP = "127.0.0.1";
        tsIP = "100.64.0.1";
      };
      vps = {
        hostName = "vps";
        hostIP = "192.0.2.1";
        tsIP = "100.64.0.2";
      };
      m1s = {
        hostName = "m1s";
        hostIP = "192.0.2.2";
        tsIP = "100.64.0.3";
      };
      nixvm = {
        hostName = "nixvm";
        hostIP = "192.0.2.3";
        tsIP = "100.64.0.4";
      };
    };
  };

  # Enable quadlet autoEscape
  virtualisation.quadlet.autoEscape = true;

  # Base directory overrides and stack configurations
  # Stacks with default settings are auto-enabled via autoEnabledStacks; only stacks requiring secrets/config appear below
  hmStacks = lib.recursiveUpdate autoEnabledStacks {
    common = {
      stacksConfigDir = "/tmp/stacks/config";
      stacksDataDir = "/tmp/stacks/data";
      stacksMediaDir = "/tmp/stacks/media";
      authUrl = "https://auth.example.com";
      ntfyUrl = "https://ntfy.example.com";
    };

    alertmanager = {
      settings = {};
      ntfy = {
        enable = true;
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
      agentUsername = dummySecretFile;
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
        adminProvisioning.password = dummySecretFile;
        actionsSecrets = {
          apiToken = dummySecretFile;
          orgs.example.EXAMPLE_SECRET = dummySecretFile;
        };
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
      domain = "example.com";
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
}
