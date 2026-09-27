{
  config,
  lib,
  dummySecretFile,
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

  # Stacks with default oidc client secrets inherit from Authelia; only stacks requiring custom secret overrides appear below
  hmStacks = lib.recursiveUpdate autoEnabledOidc {
    authelia.oidc = {
      hmacSecretFile = dummySecretFile;
      jwksRsaKeyFile = dummySecretFile;
      defaultclientSecret = dummySecretFile;
      defaultclientSecretHash = dummySecretFile;
    };

    forgejo.oidc = {
      clientSecret = dummySecretFile;
      clientSecretHash = dummySecretFile;
    };

    frpc.oidc = {
      clientSecret = dummySecretFile;
      clientSecretHash = dummySecretFile;
    };

    grafana.oidc = {
      clientSecret = dummySecretFile;
      clientSecretHash = dummySecretFile;
    };

    homeassistant.customComponents.hacs = {
      version = "2.0.5";
      hash = "sha256-iMomioxH7Iydy+bzJDbZxt6BX31UkCvqhXrxYFQV8Gw=";
    };

    homeassistant.customComponents.oidc = {
      version = "1.2.1";
      hash = "sha256-zrOc7cRcME7v7dy4d+6kSyALdyKx+3LjetOc/cauN1c=";
    };

    jellyfin.oidc = {
      clientSecret = dummySecretFile;
      clientSecretHash = dummySecretFile;
    };

    vaultwarden.oidc = {
      clientSecret = dummySecretFile;
      clientSecretHash = dummySecretFile;
    };
  };
}
