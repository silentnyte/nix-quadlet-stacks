{
  pkgs,
  lib,
  cfg,
  configDir,
}:
with lib; let
  hacsPkg =
    if cfg.customComponents.hacs.enable && cfg.customComponents.hacs.version != null && cfg.customComponents.hacs.hash != null
    then
      pkgs.fetchzip {
        name = "hacs-${cfg.customComponents.hacs.version}";
        url = "https://github.com/hacs/integration/releases/download/${cfg.customComponents.hacs.version}/hacs.zip";
        hash = cfg.customComponents.hacs.hash;
        stripRoot = false;
      }
    else null;

  oidcPkg =
    if cfg.customComponents.oidc.enable && cfg.customComponents.oidc.version != null && cfg.customComponents.oidc.hash != null
    then
      pkgs.fetchzip {
        name = "hass-oidc-auth-${cfg.customComponents.oidc.version}";
        url = "https://github.com/christiaangoossens/hass-oidc-auth/releases/download/v${cfg.customComponents.oidc.version}/hass-oidc-auth.zip";
        hash = cfg.customComponents.oidc.hash;
        stripRoot = false;
      }
    else null;
in
  pkgs.writeShellApplication {
    name = "homeassistant-provision-custom-components";
    runtimeInputs = [
      pkgs.coreutils
    ];
    text = ''
      CUSTOM_DIR="${configDir}/custom_components"
      mkdir -p "$CUSTOM_DIR"

      ${optionalString (hacsPkg != null) ''
        # Provision HACS (only if not present, allowing HACS to self-update thereafter)
        HACS_DEST="$CUSTOM_DIR/hacs"
        if [ ! -d "$HACS_DEST" ] || [ -z "$(ls -A "$HACS_DEST" 2>/dev/null)" ]; then
          echo "Provisioning HACS ${cfg.customComponents.hacs.version}..."
          TMP_DEST=$(mktemp -d "$CUSTOM_DIR/.hacs.tmp.XXXXXX")
          cp -r "${hacsPkg}/." "$TMP_DEST/"
          chmod -R u+w "$TMP_DEST"
          rm -rf "$HACS_DEST"
          mv "$TMP_DEST" "$HACS_DEST"
        fi
      ''}

      ${optionalString (oidcPkg != null) ''
        # Provision hass-oidc-auth
        OIDC_DEST="$CUSTOM_DIR/auth_oidc"
        OIDC_VER="${cfg.customComponents.oidc.version}"
        if [ ! -d "$OIDC_DEST" ] || [ ! -f "$OIDC_DEST/.nix_version" ] || [ "$(cat "$OIDC_DEST/.nix_version" 2>/dev/null || true)" != "$OIDC_VER" ]; then
          echo "Provisioning hass-oidc-auth $OIDC_VER..."
          TMP_DEST=$(mktemp -d "$CUSTOM_DIR/.auth_oidc.tmp.XXXXXX")
          cp -r "${oidcPkg}/." "$TMP_DEST/"
          chmod -R u+w "$TMP_DEST"
          echo "$OIDC_VER" > "$TMP_DEST/.nix_version"
          rm -rf "$OIDC_DEST"
          mv "$TMP_DEST" "$OIDC_DEST"
        fi
      ''}
    '';
  }
