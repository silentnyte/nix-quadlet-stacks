{
  config,
  lib,
  ciFixtures,
  ...
}: let
  # Automatically discover all stack modules defining an oidc.nix
  allOidcStacks =
    lib.filter (name: name != "template" && builtins.pathExists (../quadlet-stacks + "/${name}/oidc.nix"))
    (builtins.attrNames (builtins.readDir ../quadlet-stacks));

  # Auto-enable oidc for all discovered oidc stacks (overrideable with mkDefault)
  autoEnabledOidc = lib.genAttrs allOidcStacks (_: {oidc.enable = lib.mkDefault true;});

  # Optional list of OIDC stacks to exclude from test assertion during debugging
  excludedOidcStacks = [];
  untestedOidcStacks = lib.filter (name: !(lib.elem name excludedOidcStacks || (config.hmStacks ? ${name} && (config.hmStacks.${name}.oidc.enable or false)))) allOidcStacks;
in {
  imports = [./ci.nix];

  # Guard: fail CI if any stack providing oidc.nix is not evaluated in tests/ci-oidc.nix
  assertions = [
    {
      assertion = untestedOidcStacks == [];
      message = "CI OIDC coverage failure: The following stacks define oidc.nix but are not enabled in tests/ci-oidc.nix: ${lib.concatStringsSep ", " untestedOidcStacks}";
    }
  ];

  # Stacks with default oidc client secrets inherit from Authelia; custom secret overrides live in tests/fixtures.nix
  hmStacks = lib.recursiveUpdate autoEnabledOidc ciFixtures.oidc;
}
