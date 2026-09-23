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
    exec /app/bootstrap.sh
  '';
}
