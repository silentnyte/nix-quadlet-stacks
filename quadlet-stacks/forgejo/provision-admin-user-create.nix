{
  pkgs,
  cfg,
  giteaPath,
  configDir,
  stackMain,
}:
pkgs.writeShellApplication {
  name = "forgejo-admin-user-create";
  runtimeInputs = with pkgs; [
    podman
    gnugrep
    coreutils
  ];
  bashOptions = [
    "errexit"
    "nounset"
    "pipefail"
  ];
  text = ''
    CONTAINER_NAME="${stackMain}"
    CONFIG_PATH="${giteaPath}${configDir}/conf/app.ini"
    ADMIN_USERNAME="${cfg.adminProvisioning.adminUser.userName}"
    ADMIN_EMAIL="${cfg.adminProvisioning.adminUser.email}"

    # Post-Start Readiness Check: Wait for Forgejo CLI to become responsive (up to 30s)
    echo "Waiting for Forgejo ($CONTAINER_NAME) database and CLI to become ready..."
    READY=false
    USER_LIST=""
    for _ in {1..30}; do
      if USER_LIST=$(podman exec -u git "$CONTAINER_NAME" forgejo -c "$CONFIG_PATH" admin user list 2>/dev/null); then
        echo "Forgejo is ready for user provisioning."
        READY=true
        break
      fi
      sleep 1
    done

    if [ "$READY" != "true" ]; then
      echo "Error: Timed out waiting for Forgejo ($CONTAINER_NAME) CLI to become ready." >&2
      exit 1
    fi

    if grep -qE "^\s*[0-9]+\s+$ADMIN_USERNAME\s+" <<< "$USER_LIST"; then
      echo "Forgejo admin user '$ADMIN_USERNAME' already exists. Skipping creation."
      exit 0
    fi

    ADMIN_PASSWORD=$(< "${cfg.adminProvisioning.adminPassword}")

    echo "Creating Forgejo admin user '$ADMIN_USERNAME'..."
    podman exec -u git "$CONTAINER_NAME" forgejo -c "$CONFIG_PATH" admin user create \
      --username "$ADMIN_USERNAME" \
      --email "$ADMIN_EMAIL" \
      --password "$ADMIN_PASSWORD" \
      --admin
    echo "Forgejo admin user '$ADMIN_USERNAME' created successfully."
  '';
}
