{
  config,
  lib,
  pkgs,
  stackCommon,
  ...
}:
with lib; let
  stack = "homeassistant";
  cfg = config.hmStacks.${stack};
  configDir = "${stackCommon.stacksConfigDir}/${stack}";

  customComponentSubmodule = types.submodule ({
    name,
    config,
    ...
  }: {
    options = {
      enable = mkOption {
        type = types.bool;
        default = config.package != null;
        defaultText = literalExpression "package != null";
        description = "Whether to provision this custom component (enabled automatically when a package or version, url, and hash are provided).";
      };

      domain = mkOption {
        type = types.str;
        default = name;
        defaultText = literalExpression "<name>";
        description = "Target subdirectory name under `custom_components/` (the Home Assistant integration domain).";
      };

      version = mkOption {
        type = types.nullOr types.str;
        default = null;
        description = "Release version of the custom component.";
      };

      url = mkOption {
        type = types.nullOr types.str;
        default = null;
        description = "Download URL for the custom component archive.";
      };

      hash = mkOption {
        type = types.nullOr types.str;
        default = null;
        description = "SRI hash for the custom component archive.";
      };

      stripRoot = mkOption {
        type = types.bool;
        default = false;
        description = "Whether to strip the top-level directory when extracting the archive.";
      };

      manageVersion = mkOption {
        type = types.bool;
        default = true;
        description = ''
          Whether Nix should strictly enforce the installed version via a `.nix_version` marker file.
          When `true` (default), Nix overwrites the component whenever `version` (or `package`) changes.
          When `false` (e.g. for HACS), Nix only bootstraps the component if the target directory is missing or empty, allowing it to self-update via the Home Assistant UI.
        '';
      };

      package = mkOption {
        type = types.nullOr types.package;
        default =
          if config.version != null && config.url != null && config.hash != null
          then
            pkgs.fetchzip {
              name = "${config.domain}-${config.version}";
              inherit (config) url hash stripRoot;
            }
          else null;
        defaultText = literalExpression "pkgs.fetchzip { ... } (when version, url, and hash are set)";
        description = "Derivation containing the custom component files (defaults to fetching `url` with `hash`, or can be set directly to a Nix package such as `pkgs.home-assistant-custom-components.<name>`).";
      };
    };
  });

  enabledComponents = filterAttrs (_: comp: comp.enable && comp.package != null) cfg.customComponents;

  mkProvisionSnippet = comp: let
    ver =
      if comp.version != null
      then comp.version
      else baseNameOf (toString comp.package);
  in ''
    DEST="$CUSTOM_DIR/${comp.domain}"
    if [ -d "${comp.package}/custom_components/${comp.domain}" ]; then
      SRC="${comp.package}/custom_components/${comp.domain}"
    else
      SRC="${comp.package}"
    fi

    ${
      if comp.manageVersion
      then ''
        # Strictly version-managed by Nix
        VER="${ver}"
        if [ ! -d "$DEST" ] || [ ! -f "$DEST/.nix_version" ] || [ "$(cat "$DEST/.nix_version" 2>/dev/null || true)" != "$VER" ]; then
          echo "Provisioning custom component ${comp.domain} ($VER)..."
          TMP_DEST=$(mktemp -d "$CUSTOM_DIR/.${comp.domain}.tmp.XXXXXX")
          cp -r "$SRC/." "$TMP_DEST/"
          chmod -R u+w "$TMP_DEST"
          echo "$VER" > "$TMP_DEST/.nix_version"
          rm -rf "$DEST"
          mv "$TMP_DEST" "$DEST"
        fi
      ''
      else ''
        # Bootstrap-only (allows self-updating via Home Assistant UI)
        if [ ! -d "$DEST" ] || [ -z "$(ls -A "$DEST" 2>/dev/null)" ]; then
          echo "Bootstrapping custom component ${comp.domain} (${ver})..."
          TMP_DEST=$(mktemp -d "$CUSTOM_DIR/.${comp.domain}.tmp.XXXXXX")
          cp -r "$SRC/." "$TMP_DEST/"
          chmod -R u+w "$TMP_DEST"
          rm -rf "$DEST"
          mv "$TMP_DEST" "$DEST"
        fi
      ''
    }
  '';

  provisionCustomComponentsScript = pkgs.writeShellApplication {
    name = "homeassistant-provision-custom-components";
    runtimeInputs = [
      pkgs.coreutils
    ];
    text = ''
      CUSTOM_DIR="${configDir}/custom_components"
      mkdir -p "$CUSTOM_DIR"

      ${concatMapStringsSep "\n" mkProvisionSnippet (attrValues enabledComponents)}
    '';
  };
in {
  options.hmStacks.${stack}.customComponents = mkOption {
    type = types.attrsOf customComponentSubmodule;
    default = {};
    description = ''
      Declarative Home Assistant custom components to provision into `custom_components/<domain>`.
      Supports any custom component via `url`/`version`/`hash` or a direct `package`.
    '';
  };

  config = mkIf (cfg.enable && enabledComponents != {}) {
    virtualisation.quadlet.containers.${stack}.serviceConfig.ExecStartPre = [
      (getExe provisionCustomComponentsScript)
    ];
  };
}
