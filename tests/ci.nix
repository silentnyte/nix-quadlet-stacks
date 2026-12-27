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

  # Expose dummy secret file helper for flake.nix CI configs
  _module.args = {
    inherit dummySecretFile;
  };

  # Enable quadlet autoEscape
  virtualisation.quadlet.autoEscape = true;

  # Base directory overrides and stack configurations
  # Stacks with default settings are auto-enabled via autoEnabledStacks; only stacks requiring secrets/config appear below
  hmStacks = lib.recursiveUpdate autoEnabledStacks {
    common = {
      systemName = "ci";
      hostName = "ci";
      hostIP = "127.0.0.1";
      containerSubnet = "10.0.1";
      subdomain = "ci";
      domain = "example.com";
      internalCIDRs = ["10.0.1.0/24" "fd00:ci:1::/64"];
      trustedSiteCIDRs = ["10.0.0.0/16" "fd00:ci::/48"];
      reverseDnsZones = ["0.10.in-addr.arpa"];
      timeZone = "UTC";
      adminUser = {
        userName = "admin";
        email = "admin@example.com";
      };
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
        adminProvisioning.adminPassword = dummySecretFile;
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
