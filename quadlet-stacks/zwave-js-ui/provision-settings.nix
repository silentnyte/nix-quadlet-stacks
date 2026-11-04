{
  lib,
  pkgs,
  cfg,
  dataDir,
}:
pkgs.writeShellApplication {
  name = "zwave-js-ui-provision-settings";
  runtimeInputs = with pkgs; [
    coreutils
    jq
  ];
  text = ''
    if [ ! -f "${dataDir}/settings.json" ]; then
      echo "Seeding initial settings.json for zwave-js-ui..."
      install -D -m 0600 "${cfg.settingsFile}" "${dataDir}/settings.json"
      ${lib.optionalString (cfg.mqtt.enable && cfg.mqtt.password != null) ''
      if [ -f "${cfg.mqtt.password}" ]; then
        PASS=$(cat "${cfg.mqtt.password}")
        jq --arg pass "$PASS" '.mqtt.password = $pass' "${dataDir}/settings.json" > "${dataDir}/settings.json.tmp"
        mv "${dataDir}/settings.json.tmp" "${dataDir}/settings.json"
        chmod 0600 "${dataDir}/settings.json"
      fi
    ''}
    fi
  '';
}
