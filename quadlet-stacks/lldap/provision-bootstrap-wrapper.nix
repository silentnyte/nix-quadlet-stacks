{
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
  text = ''
    #!/usr/bin/env bash
    set -euo pipefail

    HASH_FILE="/data/.bootstrap_hash"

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

    CURRENT_HASH=$(printf '%s\n%s' "${
      if cfg.bootstrap.cleanUp
      then "true"
      else "false"
    }" "$(sha256sum "''${FILES[@]}" 2>/dev/null)" | sha256sum | awk '{print $1}')

    if [ -f "$HASH_FILE" ] && [ "$(< "$HASH_FILE")" = "$CURRENT_HASH" ]; then
      echo "LLDAP bootstrap configuration unchanged (hash: $CURRENT_HASH). Skipping bootstrap."
      exit 0
    fi

    echo "LLDAP bootstrap configuration changed or initial run. Running bootstrap..."
    export LLDAP_ADMIN_USERNAME="${cfg.adminUser.userName}"
    export LLDAP_ADMIN_PASSWORD="$(cat /run/secrets/admin_password)"
    export USER_CONFIGS_DIR="${userConfigsDir}"
    export GROUP_CONFIGS_DIR="${groupConfigsDir}"
    export USER_SCHEMAS_DIR="${userSchemasDir}"
    export GROUP_SCHEMAS_DIR="${groupSchemasDir}"
    export DO_CLEANUP="${
      if cfg.bootstrap.cleanUp
      then "true"
      else "false"
    }"

    if /app/bootstrap.sh; then
      echo "$CURRENT_HASH" > "$HASH_FILE"
      echo "✓ LLDAP bootstrap complete (hash: $CURRENT_HASH)"
    else
      echo "⚠ LLDAP bootstrap failed. Hash not updated."
      exit 1
    fi
  '';
}
