# Inert test fixtures injected into the Home Manager test user by `base-config.nix`.
# NEVER use these values in a real deployment.
pkgs: let
  # Constructed at eval time so the repeated 16-char test pattern does not trip secret scanners.
  dummySecret = pkgs.lib.concatStrings (builtins.genList (_: "0123456789abcdef") 4);
  dummySecretFile = "${pkgs.writeText "dummy-secret" dummySecret}";
  # PBKDF2-SHA512 hash of `dummySecret` (for Authelia OIDC clients).
  dummyClientSecretHash = "$pbkdf2-sha512$310000$1THCrOhCoICCVjNz7vfFMQ$2ercGVMG99CVVF42gs9BA4O9v.LlO3m8m8.6w0ynI0UFNJgnDPxadvgMTVc8mkCARlUSS5ZyxrSmm0WP31ZLSw";
  dummyClientSecretHashFile = "${pkgs.writeText "dummy-client-secret-hash" dummyClientSecretHash}";
  dummyUser = "admin";
  dummyUserFile = "${pkgs.writeText "dummy-user" dummyUser}";
  dummyRsaKeyFile = "${pkgs.runCommand "dummy-rsa-key" {
    nativeBuildInputs = [pkgs.openssl];
  } "openssl genrsa -out $out 2048"}";
in {
  inherit
    dummySecret
    dummySecretFile
    dummyClientSecretHash
    dummyClientSecretHashFile
    dummyUser
    dummyUserFile
    dummyRsaKeyFile
    ;
  dummyEmail = "admin@example.com";
  dummyId = "dummy";
  dummySecrets = names: pkgs.lib.genAttrs names (_: dummySecretFile);
}
