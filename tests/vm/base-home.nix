# Base Home Manager configuration for VM integration tests.
{
  config,
  lib,
  ...
}:
with lib; {
  options.hmStacksTests = {
    memorySize = mkOption {
      type = types.int;
      default = 2048;
      description = "Memory size of the integration test VM in MiB. Override per stack or suite.";
    };

    diskSize = mkOption {
      type = types.int;
      default = 8192;
      description = "Disk size of the integration test VM in MiB. Override per stack or suite.";
    };

    extraExpectedUnits = mkOption {
      type = types.listOf types.str;
      default = [];
      description = "Additional systemd user units expected to reach active (running).";
    };

    extraAllowedHttpCodes = mkOption {
      type = types.attrsOf (types.listOf types.str);
      default = {};
      description = "Additional HTTP status codes accepted per container name during URL probes.";
    };

    collectAllFailures = mkOption {
      type = types.bool;
      default = false;
      description = "Continue running all checks after failures and print a combined failure summary before exiting non-zero.";
    };

    expectedFailures = mkOption {
      type = types.listOf types.str;
      default = [];
      description = ''
        Substrings expected to appear in recorded check failures (implies `collectAllFailures = true`).
        When non-empty, `check.sh` exits 0 if and only if every expected pattern was caught.
      '';
    };

    checkOwnership = mkOption {
      type = types.bool;
      default = true;
      description = "Verify persistent host files under stacksConfigDir and stacksDataDir are owned by common.uid:common.gid (excluding `:U` volumes).";
    };

    ownershipExcludePaths = mkOption {
      type = types.listOf types.str;
      default = [];
      description = "Additional host directory paths excluded from the non-operator UID:GID ownership audit (auto-includes `:U` volume mounts).";
    };
  };

  config = {
    home = {
      username = "ci";
      homeDirectory = "/home/ci";
      stateVersion = "26.11";
    };

    services.podman = {
      enable = mkDefault true;
      settings.containers.network.dns_bind_port = mkDefault 1153;
    };

    virtualisation.quadlet = {
      enable = mkDefault true;
      autoEscape = mkDefault true;
    };

    hmStacks.common = {
      systemName = mkDefault "ci";
      hostName = mkDefault "ci";
      subdomain = mkDefault "ci";
      domain = mkDefault "example.com";
      uid = mkDefault 1000;
      gid = mkDefault 100;
      timeZone = mkDefault "UTC";
      adminUser = {
        userName = mkDefault "admin";
        email = mkDefault "admin@example.com";
      };
      stacksConfigDir = mkDefault "${config.home.homeDirectory}/stacks/config";
      stacksDataDir = mkDefault "${config.home.homeDirectory}/stacks/data";
      stacksMediaDir = mkDefault "${config.home.homeDirectory}/stacks/media";
    };
  };
}
