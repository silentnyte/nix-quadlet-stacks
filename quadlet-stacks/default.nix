_: let
  # Auto-discover subdirectories containing a default.nix file
  readSubdirs = basePath:
    builtins.concatMap (
      name:
        if builtins.pathExists (basePath + "/${name}/default.nix")
        then [(basePath + "/${name}")]
        else []
    ) (builtins.attrNames (builtins.readDir basePath));
in {
  # This module will import all submodules (the default.nix in each subfolder).
  # Each module should have a enable flag, which is false by default.
  # Enabling certain modules should happen in a profile (see the profiles folder on root level).
  # Additionally, you can also enable certain modules and settings in your user configuration.

  # When you add a new module, make sure to add an enable flag which defaults to false, so your options won't be automatically set.
  imports =
    [
      ./stack-common.nix
      ./stack-defaults.nix
      ./stack-files.nix
      ./stack-secrets.nix
      ./stack-sockets.nix
      ./alloy/alloy-ext.nix
      ./authelia/authelia-ext.nix
      ./backup-ext.nix
      ./dynacat/dynacat-ext.nix
      ./gatus/gatus-ext.nix
      ./homepage/homepage-ext.nix
      ./socket-proxy/socket-proxy-ext.nix
      ./traefik/traefik-ext.nix
    ]
    ++ (readSubdirs ./.); # Import subdirectories
}
