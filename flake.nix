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
    inherit (nixpkgs) lib;
    forAllSystems = lib.genAttrs [
      "aarch64-linux"
      "i686-linux"
      "x86_64-linux"
      "aarch64-darwin"
    ];
    scenarios = import ./tests/vm/scenarios.nix {inherit lib;};
  in {
    stackModules.default = ./quadlet-stacks/default.nix;

    homeModules.default = {
      imports = [
        quadlet-nix.homeManagerModules.quadlet
        ./quadlet-stacks/default.nix
      ];
    };

    lib = {
      mkIntegrationTest = import ./tests/vm/mk-integration-test.nix {
        inherit
          self
          home-manager
          ;
      };
      stackTestModules = scenarios.testModules;
      # Authoritative list of evaluated container images across all stacks (excluding template/test fixtures).
      # Consumed by Trivy CVE scanning and the Renovate image-coverage CI guard.
      ciImages = let
        ciCfg = self.homeConfigurations.ci-oidc.config;
        stackContainers =
          lib.filterAttrs (
            name: _: name != "template" && !(lib.hasPrefix "test-" name)
          )
          ciCfg.virtualisation.quadlet.containers;
        containerImages = lib.filter (img: img != null && img != "") (
          lib.mapAttrsToList (_: c: c.containerConfig.image or null) stackContainers
        );
        commonImages = lib.attrValues ciCfg.hmStacks.common.images;
      in
        lib.unique (lib.sort builtins.lessThan (containerImages ++ commonImages));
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

    # NixOS VM integration tests (Linux only; kept outside `checks`/`packages` so `nix flake check` stays fast and sandboxed).
    # Run with: nix build .#integrationTests.x86_64-linux.<name> --no-link --option sandbox false -L
    integrationTests = forAllSystems (
      system: let
        pkgs = nixpkgs.legacyPackages.${system};
      in
        lib.optionalAttrs (builtins.elem system [
          "aarch64-linux"
          "x86_64-linux"
        ]) (
          (lib.mapAttrs' (
              name: module:
                lib.nameValuePair "${name}-integration" (self.lib.mkIntegrationTest {
                  inherit pkgs;
                  name = "${name}-integration";
                  modules = [module];
                })
            )
            self.lib.stackTestModules)
          // {
            core-canary = self.lib.mkIntegrationTest {
              inherit pkgs;
              name = "core-canary";
              modules = [(import ./tests/vm/suites/core-canary.nix {inherit (self.lib) stackTestModules;})];
              waitTimeout = 900;
            };
            harness-selftest = self.lib.mkIntegrationTest {
              inherit pkgs;
              name = "harness-selftest";
              modules = [./tests/vm/suites/harness-selftest.nix];
              waitTimeout = 300;
              stabilityGrace = 10;
              urlTimeout = 10;
            };
          }
        )
    );

    # Formatter
    formatter = forAllSystems (system: nixpkgs.legacyPackages.${system}.alejandra);
  };
}
