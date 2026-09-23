{
  lib,
  pkgs,
  ...
}: {
  # Create permission check scripts for ExecStartPre
  # Accepts either a single check or a list of checks
  # Example usage:
  # serviceConfig = {
  #   # Verify directory ownership before starting container
  #   ExecStartPre = utils.mkPermissionCheckScript {
  #     path = dataDir;
  #     expectedUid = 165533;
  #     expectedGid = 100;
  #   };
  # };

  mkPermissionCheckScript = checks: let
    # Normalize to a list (support both single check and list of checks)
    checkList =
      if builtins.isList checks
      then checks
      else [checks];

    # Generate check code for each directory
    checkCommands =
      lib.concatMapStringsSep "\n" (check: ''
        EXPECTED_UID=${toString check.expectedUid}
        EXPECTED_GID=${toString check.expectedGid}
        ACTUAL_UID=$(${pkgs.coreutils}/bin/stat -c '%u' "${check.path}")
        ACTUAL_GID=$(${pkgs.coreutils}/bin/stat -c '%g' "${check.path}")

        if [ "$ACTUAL_UID" != "$EXPECTED_UID" ] || [ "$ACTUAL_GID" != "$EXPECTED_GID" ]; then
          echo "ERROR: ${check.path} has incorrect ownership: $ACTUAL_UID:$ACTUAL_GID"
          echo "Expected: $EXPECTED_UID:$EXPECTED_GID"
          echo "Run: sudo chown $EXPECTED_UID:$EXPECTED_GID ${check.path}"
          exit 1
        fi
        echo "✓ Directory ownership verified for ${check.path}: $ACTUAL_UID:$ACTUAL_GID"
      '')
      checkList;
  in
    pkgs.writeShellScript "check-permissions" checkCommands;

  mkGatusEndpoints = containers: let
    mkAlert = alert:
      {inherit (alert) type;}
      // lib.optionalAttrs (alert.description != "") {inherit (alert) description;}
      // lib.optionalAttrs (alert.failureThreshold != null) {"failure-threshold" = alert.failureThreshold;}
      // lib.optionalAttrs (alert.sendOnResolved != null) {"send-on-resolved" = alert.sendOnResolved;};

    mkEndpoint = ext:
      {
        inherit (ext) url interval conditions;
        name = ext.displayName;
      }
      // lib.optionalAttrs (ext.group != null) {inherit (ext) group;}
      // lib.optionalAttrs (ext.alerts != []) {alerts = map mkAlert ext.alerts;}
      // ext.extraConfig;
  in
    lib.concatLists (
      lib.mapAttrsToList (
        _cName: container: let
          ext = container.gatus-ext;
        in
          if !ext.enable
          then []
          else [(mkEndpoint ext)] ++ (map mkEndpoint ext.extraEndpoints)
      ) (lib.filterAttrs (_n: c: c.gatus-ext.enable) containers)
    );

  # Render a template file by replacing {{key}} placeholders with values from an attrset
  # Example usage:
  #   genSettingsFile ./settings.yaml {
  #     nixStoreFileName = "${name}-config.yaml"
  #     vars = {
  #       host = "example.com";
  #       port = "8080";
  #     };
  #   };
  genSettingsFile = templateFile: {
    nixStoreFileName ? "config.yaml",
    vars,
  }: let
    placeholders = map (k: "{{${k}}}") (lib.attrNames vars);
    values = lib.attrValues vars;

    renderedText =
      lib.replaceStrings placeholders values
      (builtins.readFile templateFile);
  in
    pkgs.writeText nixStoreFileName renderedText;

  # Create a gomplate rendering script for ExecStartPre
  # Example usage:
  #   serviceConfig.ExecStartPre = getExe (utils.mkGomplateScript {
  #     scriptName = "immich-config";
  #     templateFile = configTemplate;
  #     runtimeConfigPath = "/run/user/1000/immich/config.json";
  #   });
  mkGomplateScript = {
    name ? "gomplate-config",
    templateFile,
    runtimeConfigPath,
    gomplateArgs ? [],
  }:
    pkgs.writeShellApplication {
      inherit name;
      runtimeInputs = with pkgs; [gomplate coreutils];
      text = ''
        install -D -m 600 /dev/null ${runtimeConfigPath}
        gomplate ${lib.escapeShellArgs gomplateArgs} -f ${templateFile} > ${runtimeConfigPath}
      '';
    };
}
