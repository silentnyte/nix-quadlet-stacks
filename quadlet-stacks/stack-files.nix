# ==============================================================================
# STACK-FILES CONTRACT
# ------------------------------------------------------------------------------
# Input:  virtualisation.quadlet.containers.<name>.stack-files = [ "src:dest[:mode]" ]
# Output: Generates helper script `copy-configs-<name>`
#         Injects `serviceConfig.ExecStartPre = [ copyScript ]`
# Mechanics: Runs `${pkgs.coreutils}/bin/install -D -m <mode> <src> <dest>`
#            before container boot to provide mutable/permission-safe configs.
# See ARCHITECTURE.md for complete mapping and mechanics.
# ==============================================================================
{
  lib,
  pkgs,
  ...
}:
with lib; {
  # Extend quadlet container options with declarative config-file copy support.
  #
  # Each string is colon-separated, mirroring the volume mount syntax:
  #
  #   "src:dest"           — copy src to dest, default mode 0440
  #   "src:dest:mode"      — copy src to dest with explicit permission bits
  #
  # Usage:
  #
  #   virtualisation.quadlet.containers.myapp = {
  #     stack-files = [
  #       "${cfg.settingsFile}:${dataDir}/config.toml"
  #       "${cfg.settingsExtra}:${dataDir}/extra.yaml:0440"
  #     ];
  #   };
  #
  # Why we copy configurations instead of mounting Nix store paths directly:
  # 1. Nix-store files are read-only and world-readable (typically mode 0444). Some security-sensitive
  #    container services (e.g. database engines, SSH utilities, or custom webapps) check configuration
  #    permissions at startup and will crash or refuse to load if config files are world-readable.
  # 2. Certain containers expect to be able to write back to, modify, or update lock files in the same
  #    directory where their configuration resides. Directly mounting a Nix store path makes the entire
  #    target folder layout immutable, breaking these applications.
  #
  # The module emits a single ExecStartPre entry that runs
  # `install -D -m <mode> <src> <dest>` for every listed entry,
  # unconditionally on every container start. This guarantees the mutable copy
  # is always in sync with the Nix-evaluated config after
  # `nixos-rebuild switch` + service restart, while satisfying safety permission checks.
  options.virtualisation.quadlet.containers = mkOption {
    type = types.attrsOf (
      types.submodule (
        {
          name,
          config,
          ...
        }: let
          cfg = config.stack-files;

          parseEntry = str: let
            parts = splitString ":" str;
            # parts[0] = src, parts[1] = dest, parts[2] = mode (optional)
          in {
            src = elemAt parts 0;
            dest = elemAt parts 1;
            mode =
              if length parts >= 3
              then elemAt parts 2
              else "0440";
          };

          copyCommands =
            concatMapStringsSep "\n" (
              str: let
                e = parseEntry str;
              in ''
                echo "→ config [${name}]: ${e.src} → ${e.dest}"
                ${pkgs.coreutils}/bin/install -D -m ${e.mode} ${e.src} ${e.dest}
                echo "✓ config ready: ${e.dest}"
              ''
            )
            cfg;

          copyScript = pkgs.writeShellScript "copy-configs-${name}" copyCommands;
        in {
          options.stack-files = mkOption {
            type = types.listOf types.str;
            default = [];
            description = ''
              List of config-file copy definitions in "src:dest" or "src:dest:mode"
              format, mirroring the volume mount syntax.

              Each entry is copied from the Nix store into the mutable destination
              path via ExecStartPre before the container starts.

              `src`  — Nix-store path of the generated config file.
              `dest` — Absolute destination path the container will read from.
              `mode` — File permission bits (default: 0640).
            '';
          };

          config = mkIf (cfg != []) {
            serviceConfig.ExecStartPre = [
              "${copyScript}"
            ];
          };
        }
      )
    );
  };
}
