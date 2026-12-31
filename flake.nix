{
  description = "Custom rootless Podman stacks via quadlet-nix";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";
    home-manager = {
      url = "github:nix-community/home-manager/release-26.11";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    quadlet-nix = {
      url = "github:SEIAROTg/quadlet-nix";
    };
  };

  outputs = {
    self,
    nixpkgs,
    home-manager,
    quadlet-nix,
    ...
  }: let
    forAllSystems = nixpkgs.lib.genAttrs [
      "aarch64-linux"
      "i686-linux"
      "x86_64-linux"
      "aarch64-darwin"
    ];
  in {
    stackModules.default = ./quadlet-stacks/default.nix;

    homeModules.default = {
      imports = [
        quadlet-nix.homeManagerModules.quadlet
        ./quadlet-stacks/default.nix
      ];
    };

    homeConfigurations.ci = home-manager.lib.homeManagerConfiguration {
      pkgs = nixpkgs.legacyPackages."x86_64-linux";
      modules = [
        self.homeModules.default
        ./quadlet-stacks/template
        ./tests/ci.nix
        ({dummySecretFile, ...}: {
          hmStacks.template = {
            enable = true;
            secret = dummySecretFile;
            secretEnv = dummySecretFile;
          };
        })
      ];
    };

    homeConfigurations.ci-oidc = home-manager.lib.homeManagerConfiguration {
      pkgs = nixpkgs.legacyPackages."x86_64-linux";
      modules = [
        self.homeModules.default
        ./quadlet-stacks/template
        ./quadlet-stacks/template/oidc.nix
        ./tests/ci-oidc.nix
        ({dummySecretFile, ...}: {
          hmStacks.template = {
            enable = true;
            secret = dummySecretFile;
            secretEnv = dummySecretFile;
            oidc.enable = true;
          };
        })
      ];
    };

    checks.x86_64-linux = {
      ci-eval = self.homeConfigurations.ci.activationPackage;
      ci-oidc-eval = self.homeConfigurations.ci-oidc.activationPackage;
    };

    # Formatter
    formatter = forAllSystems (system: nixpkgs.legacyPackages.${system}.alejandra);
  };
}
