{
  pkgs,
  cfg,
  configDir,
  stackMain,
}:
pkgs.writeShellApplication {
  name = "forgejo-admin-user-create";
  runtimeInputs = [
    pkgs.podman
    pkgs.coreutils
  ];
  bashOptions = [
    "errexit"
    "nounset"
    "pipefail"
  ];
  text = ''
    CONTAINER_NAME="${stackMain}"
    CONFIG_PATH="${cfg.giteaPath}${configDir}/conf/app.ini"

    podman exec -u git "$CONTAINER_NAME" forgejo -c "$CONFIG_PATH" admin user create \
      --username "${cfg.adminProvisioning.user.userName}" \
      --email "${cfg.adminProvisioning.user.email}" \
      --password "$(cat "${cfg.adminProvisioning.password}")" \
      --admin \
      || exit 0
  '';
}
