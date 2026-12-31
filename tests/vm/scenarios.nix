# Assembles VM integration test modules from shared `tests/fixtures.nix` + `tests/vm/overrides.nix`,
# plus any optional custom scenario files under `quadlet-stacks/<stack>/vm-tests/*.nix`.
#
# Standard stacks require zero per-stack `vm-tests/` boilerplate; every non-excluded stack in
# `quadlet-stacks/` automatically gets a `<stack>` module (`<stack>-integration`).
{lib}: let
  stacksDir = ../../quadlet-stacks;
  overrides = import ./overrides.nix;
  entries = builtins.readDir stacksDir;

  allStackDirs = lib.filter (
    name:
      name
      != "template"
      && entries.${name} == "directory"
      && builtins.pathExists (stacksDir + "/${name}/default.nix")
  ) (builtins.attrNames entries);

  testableStacks = lib.filter (name: !(lib.elem name overrides.excludedStacks)) allStackDirs;

  # Base module enabling `<stack>` with its shared fixture from `tests/fixtures.nix`
  mkFixtureModule = name: {
    lib,
    pkgs,
    dummySecretFile,
    dummyClientSecretHashFile,
    dummyRsaKeyFile,
    dummyUserFile,
    dummySecrets,
    ...
  }: let
    fixtures = import ../fixtures.nix {
      inherit
        lib
        pkgs
        dummySecretFile
        dummyClientSecretHashFile
        dummyRsaKeyFile
        dummyUserFile
        dummySecrets
        ;
    };
  in {
    hmStacks.${name} = {enable = true;} // (fixtures.stacks.${name} or {});
  };

  # Fixed-point so overrides can compose other stack modules (e.g., `vaultwarden` -> `authelia` -> `traefik` + `lldap`).
  # Each module sets a unique `key` so NixOS evalModules deduplicates shared dependencies cleanly.
  baseModules = lib.fix (
    self: let
      stackOverrides = overrides.mkStackOverrides self;
    in
      lib.genAttrs testableStacks (name: {
        key = "hm-stacks-vm-test-${name}";
        imports =
          [(mkFixtureModule name)]
          ++ lib.optional (stackOverrides ? ${name}) stackOverrides.${name};
      })
  );

  # Optional custom scenario files under `quadlet-stacks/<stack>/vm-tests/*.nix`
  extraScenariosFor = name: let
    dir = stacksDir + "/${name}/vm-tests";
  in
    if builtins.pathExists dir
    then
      lib.mapAttrs' (
        file: _: let
          scenario = lib.removeSuffix ".nix" file;
          testKey =
            if scenario == "default"
            then name
            else "${name}-${scenario}";
        in
          lib.nameValuePair testKey (dir + "/${file}")
      ) (lib.filterAttrs (
        file: type: (type == "regular" || type == "symlink") && lib.hasSuffix ".nix" file
      ) (builtins.readDir dir))
    else {};

  extraModules = lib.foldl' (acc: name: acc // (extraScenariosFor name)) {} allStackDirs;
in {
  # Flat map of `<test-name>` -> Home Manager module (custom `vm-tests/` files override auto-generated defaults)
  testModules = baseModules // extraModules;
}
