{
  lib,
  pkgs,
  cfg,
  userConfigsDir,
  groupConfigsDir,
  userSchemasDir,
  groupSchemasDir,
}:
pkgs.writeTextFile {
  name = "bootstrap_wrapper.sh";
  executable = true;
  checkPhase = ''
    ${pkgs.stdenv.shellDryRun} "$target"
    ${pkgs.shellcheck}/bin/shellcheck "$target"
  '';
  text = ''
    #!/usr/bin/env bash
    set -euo pipefail

    HASH_FILE="/data/.bootstrap_hash"
    LLDAP_ADMIN_USERNAME="${cfg.adminUser.userName}"
    DO_CLEANUP="${lib.boolToString cfg.bootstrap.cleanUp}"

    # Gather all configuration files and secret files for hashing
    shopt -s nullglob
    FILES=(
      "${userConfigsDir}"/*.json
      "${groupConfigsDir}"/*.json
      "${userSchemasDir}"/*.json
      "${groupSchemasDir}"/*.json
      /run/secrets/users/*
      /run/secrets/admin_password
    )

    FILE_HASHES=$(sha256sum "''${FILES[@]}")
    CURRENT_HASH=$(printf '%s\n%s\n%s' "$LLDAP_ADMIN_USERNAME" "$DO_CLEANUP" "$FILE_HASHES" | sha256sum | awk '{print $1}')

    if [ -f "$HASH_FILE" ] && [ "$(< "$HASH_FILE")" = "$CURRENT_HASH" ]; then
      echo "LLDAP bootstrap configuration unchanged (hash: $CURRENT_HASH). Skipping bootstrap."
      exit 0
    fi

    echo "LLDAP bootstrap configuration changed or initial run. Running bootstrap..."

    # Post-Start Readiness Check: Wait for LLDAP HTTP endpoint (up to 30s)
    echo "Waiting for LLDAP server to become responsive..."
    READY=false
    for _ in {1..30}; do
      if curl -fsS -o /dev/null --connect-timeout 2 http://127.0.0.1:17170/ 2>/dev/null; then
        echo "LLDAP server is up."
        READY=true
        break
      fi
      sleep 1
    done

    if [ "$READY" != "true" ]; then
      echo "⚠ Timed out waiting for LLDAP server to become responsive." >&2
      exit 1
    fi

    LLDAP_ADMIN_PASSWORD=$(< /run/secrets/admin_password)
    export LLDAP_ADMIN_USERNAME
    export LLDAP_ADMIN_PASSWORD
    export USER_CONFIGS_DIR="${userConfigsDir}"
    export GROUP_CONFIGS_DIR="${groupConfigsDir}"
    export USER_SCHEMAS_DIR="${userSchemasDir}"
    export GROUP_SCHEMAS_DIR="${groupSchemasDir}"
    export DO_CLEANUP

    if /app/bootstrap.sh; then
      echo "$CURRENT_HASH" > "$HASH_FILE"
      echo "✓ LLDAP bootstrap complete (hash: $CURRENT_HASH)"
    else
      echo "⚠ LLDAP bootstrap failed. Hash not updated."
      exit 1
    fi
  '';
}
