# Builds a NixOS VM integration test from a list of Home Manager modules.
# Exported as `nix-quadlet-stacks.lib.mkIntegrationTest`.
{
  self,
  home-manager,
}: {
  pkgs,
  name ? "hm-stacks-integration",
  modules ? [],
  extraSpecialArgs ? {},
  extraNixosModules ? [],
  # `null` derives expected units from quadlet pods and containers; `[]` skips unit checks.
  expectedUnits ? null,
  extraExpectedUnits ? [],
  checkUrls ? true,
  extraTestScript ? "",
  testScript ? null,
  # `null` defers to `hmStacksTests.memorySize` / `hmStacksTests.diskSize`.
  memorySize ? null,
  diskSize ? null,
  waitTimeout ? 600,
  stabilityGrace ? 30,
  urlTimeout ? 60,
  globalTimeout ? null,
  registryMirror ? null,
}: let
  inherit (pkgs) lib;
  checkBudget = waitTimeout + stabilityGrace;

  defaultTestScript =
    ''
      CHECK_TIMEOUT = ${toString (checkBudget + 120)}
    ''
    + builtins.readFile ./driver.py
    + lib.optionalString (extraTestScript != "") ''

      print("=== extra test script ===")
      ${extraTestScript}
    '';

  testOptionsModule = {
    hmStacksTest = {
      inherit
        checkUrls
        expectedUnits
        extraExpectedUnits
        registryMirror
        stabilityGrace
        urlTimeout
        waitTimeout
        ;
      memorySize = lib.mkDefault memorySize;
      diskSize = lib.mkDefault diskSize;
      homeManagerModules = modules;
    };

    home-manager.extraSpecialArgs = extraSpecialArgs;
  };
in
  if !pkgs.stdenv.hostPlatform.isLinux
  then throw "lib.mkIntegrationTest: only Linux is supported, got ${pkgs.stdenv.hostPlatform.system}"
  else
    pkgs.testers.runNixOSTest {
      inherit name;

      globalTimeout =
        if globalTimeout == null
        then lib.max 1800 (checkBudget + 600)
        else globalTimeout;

      nodes.machine = {...}: {
        imports =
          [
            (import ./base-config.nix {
              inherit
                home-manager
                self
                ;
            })
            testOptionsModule
          ]
          ++ extraNixosModules;
      };

      testScript =
        if testScript == null
        then defaultTestScript
        else testScript;
    }
