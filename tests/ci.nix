{pkgs, ...}: let
  dummySecret = "insecure_ci_test_secret_0123456789abcdef";
  dummySecretFile = pkgs.writeText "dummy-secret" dummySecret;
in {
  # Context normally passed from nix-system-config
  _module.args = {
    inherit dummySecretFile;
    systemInfo = {
      systemName = "ci";
      domain = "example.com";
      hostIP = "127.0.0.1";
      persistStateDir = "/tmp/persist/state";
      persistStorageDir = "/tmp/persist/storage";
      persistMediaDir = "/tmp/persist/media";
      persistBackupDir = "/tmp/persist/backup";
    };
    hmUser = {
      username = "ci";
      uid = 1000;
    };
  };

  # Base directory overrides for evaluation
  hmStacks.common = {
    stacksConfigDir = "/tmp/stacks/config";
    stacksDataDir = "/tmp/stacks/data";
    stacksMediaDir = "/tmp/stacks/media";
  };

  # Enable stacks with dummy secret files to validate module evaluation
  hmStacks.test.enable = true;

  hmStacks.vaultwarden = {
    enable = true;
    adminToken = dummySecretFile;
  };

  hmStacks.forgejo = {
    enable = true;
    mailerPassword = dummySecretFile;
  };

  hmStacks.paperless = {
    enable = true;
    secretKey = dummySecretFile;
    dbPassword = dummySecretFile;
  };

  hmStacks.ntfy.enable = true;
  hmStacks.homepage.enable = true;
  hmStacks.traefik.enable = true;
}
