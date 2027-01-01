{
  config,
  lib,
  pkgs,
  ...
}: let
  dummyValues = import ./vm/dummy-values.nix pkgs;
  fixtures = import ./fixtures.nix (dummyValues // {inherit lib pkgs;});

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

  # Expose dummy fixtures for flake.nix CI configs and ci-oidc.nix
  _module.args =
    dummyValues
    // {
      ciFixtures = fixtures;
    };

  # Enable quadlet autoEscape
  virtualisation.quadlet.autoEscape = true;

  # Base directory overrides and stack configurations shared via tests/fixtures.nix
  hmStacks = lib.recursiveUpdate (lib.recursiveUpdate autoEnabledStacks fixtures.stacks) {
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

    # Extra CI-only coverage for optional Forgejo actionsSecrets wiring and Paperless sidecars
    forgejo.actionsSecrets = {
      apiToken = dummyValues.dummySecretFile;
      orgs.example.EXAMPLE_SECRET = dummyValues.dummySecretFile;
    };

    paperless = {
      enableTika = lib.mkDefault true;
      ftp = {
        enable = lib.mkDefault true;
        ftpPassword = lib.mkDefault dummyValues.dummySecretFile;
      };
    };
  };
}
