{
  description = "Custom rootless Podman stacks via quadlet-nix";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-25.11";
    home-manager = {
      url = "github:nix-community/home-manager/release-25.11";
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
      "x86_64-darwin"
    ];
  in {
    stackModules.default = import ./quadlet-stacks/default.nix;

    homeConfigurations.ci = home-manager.lib.homeManagerConfiguration {
      pkgs = nixpkgs.legacyPackages."x86_64-linux";
      modules = [
        quadlet-nix.homeManagerModules.quadlet
        self.stackModules.default
        {
          home = {
            username = "ci";
            homeDirectory = "/home/ci";
            stateVersion = "25.11";
          };
        }
        ./tests/ci.nix
      ];
    };

    homeConfigurations.ci-oidc = home-manager.lib.homeManagerConfiguration {
      pkgs = nixpkgs.legacyPackages."x86_64-linux";
      modules = [
        quadlet-nix.homeManagerModules.quadlet
        self.stackModules.default
        {
          home = {
            username = "ci";
            homeDirectory = "/home/ci";
            stateVersion = "25.11";
          };
        }
        ./tests/ci-oidc.nix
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
