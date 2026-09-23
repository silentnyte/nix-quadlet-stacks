{
  description = "Custom rootless Podman stacks via quadlet-nix";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-25.11";
    quadlet-nix = {
      url = "github:SEIAROTg/quadlet-nix";
    };
  };

  outputs = {nixpkgs, ...}: let
    # stackModules = (import ./podman-stacks/default.nix) {
    #   lib = nixpkgs.lib;
    #   inputs = inputs;
    # };
    forAllSystems = nixpkgs.lib.genAttrs [
      "aarch64-linux"
      "i686-linux"
      "x86_64-linux"
      "aarch64-darwin"
      "x86_64-darwin"
    ];
  in {
    # stackModules = stackModules;
    stackModules.default = import ./quadlet-stacks/default.nix;

    # Formatter
    formatter = forAllSystems (system: nixpkgs.legacyPackages.${system}.alejandra);
  };
}
