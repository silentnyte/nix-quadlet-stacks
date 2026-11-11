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
    trimTrailingNewline ? false,
  }:
    pkgs.writeShellApplication {
      inherit name;
      runtimeInputs = with pkgs; [gomplate coreutils];
      text = ''
        install -D -m 600 /dev/null ${runtimeConfigPath}
        gomplate ${lib.escapeShellArgs gomplateArgs} -f ${templateFile} > ${runtimeConfigPath}
        ${lib.optionalString trimTrailingNewline ''
          if [ "$(tail -c 1 "${runtimeConfigPath}")" = $'\n' ]; then
            truncate -s -1 "${runtimeConfigPath}"
          fi
        ''}
      '';
    };

  # Format helper for plain text / line-based config files (matches pkgs.formats.<name> interface)
  linesFormat = {
    type = lib.types.lines;
    generate = pkgs.writeText;
  };

  # Format helper for YAML files with custom tags (!include, !secret, !env_var)
  haYaml = let
    yaml = pkgs.formats.yaml {};
  in {
    inherit (yaml) type;
    generate = name: value: let
      cleanValue =
        if lib.isAttrs value
        then builtins.removeAttrs value ["__format" "__toString" "__empty"]
        else value;
      rawYaml = yaml.generate "raw-${name}" cleanValue;
    in
      pkgs.runCommand name {} ''
        sed -E "s|'(![a-zA-Z0-9_]+ [^']+)'|\1|g" "${rawYaml}" > "$out"
      '';
  };

  # Helper for Hybrid Option 3: unified settings option accepting structured data or raw path.
  # Attaches `__toString` and `__format` to attribute sets so `cfg.settings` can be:
  # 1. Interpolated directly in strings: `"${cfg.settings}:${configDir}/config.yaml"`
  # 2. Passed to `stack-files` attrsets without repeating `format`: `{ source = cfg.settings; dest = ...; }`
  # 3. Inspected as a normal Nix attribute set: `cfg.settings.server.port`
  mkSettingsOption = {
    format,
    fileName ? "config",
    default ? {},
    description ? "Structured configuration settings.",
    example ? null,
    ...
  }: let
    baseType = lib.types.either lib.types.path format.type;
    isStoreOrHostPath = s:
      lib.isString s && lib.hasPrefix "/" s && !(lib.hasInfix "\n" s);
  in
    lib.mkOption (
      {
        inherit default description;
        type =
          if default == null
          then lib.types.nullOr baseType
          else baseType;
        apply = v:
          if v == null || lib.isPath v || lib.isDerivation v || isStoreOrHostPath v
          then v
          else if lib.isAttrs v
          then
            v
            // {
              __empty = (builtins.removeAttrs v ["__format" "__toString" "__empty"]) == {};
              __format = format;
              __toString = self:
                toString (format.generate fileName (builtins.removeAttrs self ["__format" "__toString" "__empty"]));
            }
          else format.generate fileName v;
      }
      // lib.optionalAttrs (example != null) {inherit example;}
    );
}
