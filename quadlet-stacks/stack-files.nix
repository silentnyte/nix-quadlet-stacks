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
  #   "src:dest"           — copy src to dest, default mode 0640
  #   "src:dest:mode"      — copy src to dest with explicit permission bits
  #
  # Usage:
  #
  #   virtualisation.quadlet.containers.myapp = {
  #     stack-files = [
  #       "${cfg.settingsFile}:${dataDir}/config.toml"
  #       "${cfg.settingsExtra}:${dataDir}/extra.yaml:0640"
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

          fileEntrySubmodule = types.submodule {
            options = {
              source = mkOption {
                type = types.nullOr types.anything;
                description = "Structured settings (attrset, list, string lines) or file/derivation path.";
              };
              dest = mkOption {
                type = types.str;
                description = "Mutable destination file path on the host.";
              };
              format = mkOption {
                type = types.nullOr types.attrs;
                default = null;
                description = "pkgs.formats instance (with .type and .generate) used to serialize structured settings.";
              };
              mode = mkOption {
                type = types.str;
                default = "0640";
                description = "Permission mode bits for the copied file.";
              };
              name = mkOption {
                type = types.nullOr types.str;
                default = null;
                description = "Optional custom derivation name in the Nix store.";
              };
            };
          };

          resolveEntry = entry:
            if isString entry
            then let
              parts = splitString ":" entry;
              # parts[0] = src, parts[1] = dest, parts[2] = mode (optional)
            in {
              src = elemAt parts 0;
              dest = elemAt parts 1;
              mode =
                if length parts >= 3
                then elemAt parts 2
                else "0640";
            }
            else if isAttrs entry
            then let
              dest = entry.dest or (throw "stack-files [${name}]: entry attribute set must contain 'dest'");
              mode = entry.mode or "0640";
              fileName =
                if entry ? name && entry.name != null
                then entry.name
                else baseNameOf dest;

              source = entry.source or (throw "stack-files [${name}]: entry attribute set must contain 'source'");
              format =
                if entry ? format && entry.format != null
                then entry.format
                else if isAttrs source && source ? __format
                then source.__format
                else null;
              cleanSource =
                if isAttrs source && !(isDerivation source)
                then removeAttrs source ["__format" "__toString" "__empty"]
                else source;

              isStoreOrHostPath = s:
                isString s && hasPrefix "/" s && !(hasInfix "\n" s);

              src =
                if source == null
                then null
                else if isDerivation source || isPath source
                then toString source
                else if isStoreOrHostPath source
                then source
                else if format != null && format ? generate
                then format.generate fileName cleanSource
                else throw "stack-files [${name}]: 'format' (with .generate) is required to serialize '${dest}'";
            in {
              inherit src dest mode;
            }
            else throw "stack-files [${name}]: entry must be a colon-separated string or an attribute set";

          validEntries = filter (e: e.src != null && e.dest != null) (map resolveEntry cfg);

          copyCommands =
            concatMapStringsSep "\n" (
              e: ''
                echo "→ config [${name}]: ${e.src} → ${e.dest}"
                ${pkgs.coreutils}/bin/install -D -m ${escapeShellArg e.mode} ${escapeShellArg (toString e.src)} ${escapeShellArg e.dest}
                echo "✓ config ready: ${e.dest}"
              ''
            )
            validEntries;

          copyScript = pkgs.writeShellScript "copy-configs-${name}" copyCommands;
        in {
          options.stack-files = mkOption {
            type = types.listOf (types.either types.str fileEntrySubmodule);
            default = [];
            description = ''
              List of config-file copy definitions in string or attribute set format.

              1. String syntax: "src:dest" or "src:dest:mode" (mirrors volume mounts)
              2. Attribute set syntax:
                 {
                   source = cfg.settings;         # Attrset, list, string lines, or store/sops path
                   dest   = "${configDir}/config.yaml";
                   format = pkgs.formats.yaml {}; # Optional when source uses mkSettingsOption (__format)
                   mode   = "0640";               # Optional: defaults to 0640
                   name   = "config.yaml";        # Optional: custom nix-store derivation name
                 }

              Each entry is copied into the mutable destination path via ExecStartPre before
              the container starts. Structured settings are automatically serialized.
            '';
          };

          config = mkIf (validEntries != []) {
            serviceConfig.ExecStartPre = [
              "${copyScript}"
            ];
          };
        }
      )
    );
  };
}
