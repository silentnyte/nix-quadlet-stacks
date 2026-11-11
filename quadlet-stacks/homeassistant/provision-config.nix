{
  config,
  lib,
  pkgs,
  stackCommon,
  mkSettingsOption,
  haYaml,
  ...
}:
with lib; let
  stack = "homeassistant";
  cfg = config.hmStacks.${stack};
  configDir = "${stackCommon.stacksConfigDir}/${stack}";

  seedConfigurationYaml = haYaml.generate "configuration.yaml" {
    homeassistant = {
      packages = "!include_dir_named packages";
    };
    automation = "!include automations.yaml";
    scene = "!include scenes.yaml";
    script = "!include scripts.yaml";
    intent_script = "!include intent_script.yaml";
  };

  provisionConfigScript = pkgs.writeShellApplication {
    name = "homeassistant-provision-config";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.gnugrep
      pkgs.gnused
    ];
    text = ''
      CONFIG_DIR="${configDir}"
      mkdir -p "$CONFIG_DIR/packages"

      # Seed list YAML files for UI editors if missing
      for file in automations.yaml scenes.yaml; do
        if [ ! -f "$CONFIG_DIR/$file" ]; then
          echo "[]" > "$CONFIG_DIR/$file"
          chmod 644 "$CONFIG_DIR/$file"
        fi
      done

      # Seed dict YAML files if missing
      for file in scripts.yaml intent_script.yaml; do
        if [ ! -f "$CONFIG_DIR/$file" ]; then
          echo "{}" > "$CONFIG_DIR/$file"
          chmod 644 "$CONFIG_DIR/$file"
        fi
      done

      # Seed configuration.yaml if not present; otherwise ensure packages include is configured
      if [ ! -f "$CONFIG_DIR/configuration.yaml" ]; then
        install -m 644 "${seedConfigurationYaml}" "$CONFIG_DIR/configuration.yaml"
      elif ! grep -q "include_dir_named packages" "$CONFIG_DIR/configuration.yaml"; then
        echo "NOTICE: packages include directive missing in $CONFIG_DIR/configuration.yaml, adding..."
        if grep -q "^homeassistant:" "$CONFIG_DIR/configuration.yaml"; then
          sed -i '/^homeassistant:/a\  packages: !include_dir_named packages' "$CONFIG_DIR/configuration.yaml"
        else
          printf '\nhomeassistant:\n  packages: !include_dir_named packages\n' >> "$CONFIG_DIR/configuration.yaml"
        fi
      fi
    '';
  };
in {
  options.hmStacks.${stack} = {
    settings = mkSettingsOption {
      format = haYaml;
      fileName = "nix_settings.yaml";
      default = {};
      description = ''
        Structured configuration settings for Home Assistant.
        These values are serialized and provided to the container as a package via `packages/nix_settings.yaml`. Override with a custom path to supply an external file.

        <https://www.home-assistant.io/docs/configuration/packages/>
      '';
    };
  };

  config = mkIf cfg.enable {
    hmStacks.${stack}.settings = mapAttrs (_: mkDefault) (import ./settings-config.nix);

    virtualisation.quadlet.containers.${stack} = {
      serviceConfig.ExecStartPre = [
        (getExe provisionConfigScript)
      ];

      stack-files =
        optional (!(cfg.settings.__empty or false)) "${cfg.settings}:${configDir}/packages/nix_settings.yaml";
    };
  };
}
