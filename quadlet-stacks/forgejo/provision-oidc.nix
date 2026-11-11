{
  pkgs,
  lib,
  cfg,
  stack,
  stackMain,
  stackCommon,
  oidcProviderName,
}: let
  oidcArgs = [
    "--name"
    "\"${oidcProviderName}\""
    "--provider"
    "openidConnect"
    "--key"
    "\"${stack}\""
    "--auto-discover-url"
    "\"${stackCommon.authUrl}/.well-known/openid-configuration\""
    "--scopes"
    "openid"
    "--scopes"
    "email"
    "--scopes"
    "profile"
    "--scopes"
    "groups"
    "--group-claim-name"
    "groups"
    "--admin-group"
    "\"${cfg.oidc.groups.admin}\""
  ];
in
  pkgs.writeShellApplication {
    name = "forgejo-setup-oidc";
    runtimeInputs = with pkgs; [
      podman
      gawk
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
      CONFIG_PATH="${cfg.giteaPath}${
        if cfg.giteaPath == "/var/lib/gitea"
        then "/custom"
        else ""
      }/conf/app.ini"
      PROVIDER_NAME="${oidcProviderName}"

      # Post-Start Readiness Check: Wait for Forgejo CLI to become responsive (up to 30s)
      echo "Waiting for Forgejo ($CONTAINER_NAME) database and CLI to become ready..."
      READY=false
      AUTH_LIST=""
      for _ in {1..30}; do
        if AUTH_LIST=$(podman exec -u git "$CONTAINER_NAME" forgejo --config "$CONFIG_PATH" admin auth list 2>/dev/null); then
          echo "Forgejo is ready for OIDC provisioning."
          READY=true
          break
        fi
        sleep 1
      done

      if [ "$READY" != "true" ]; then
        echo "Error: Timed out waiting for Forgejo ($CONTAINER_NAME) CLI to become ready." >&2
        exit 1
      fi

      # Extract ID if provider exists
      PROVIDER_ID=$(echo "$AUTH_LIST" | grep -E "^\s*[0-9]+\s+$PROVIDER_NAME\s+" | awk '{print $1}' || true)

      # Read secret from container
      OIDC_SECRET=$(podman exec -u git "$CONTAINER_NAME" cat /run/secrets/oidc_client_secret)

      if [ -n "$PROVIDER_ID" ]; then
        echo "Found existing OIDC provider with ID: $PROVIDER_ID"
        echo "Updating OIDC configuration..."
        # shellcheck disable=SC2086
        podman exec -u git "$CONTAINER_NAME" forgejo --config "$CONFIG_PATH" admin auth update-oauth --id "$PROVIDER_ID" ${lib.concatStringsSep " " oidcArgs} --secret "$OIDC_SECRET"
        echo "OIDC provider updated successfully (ID: $PROVIDER_ID)"
      else
        echo "OIDC provider not found. Creating new provider..."
        # shellcheck disable=SC2086
        podman exec -u git "$CONTAINER_NAME" forgejo --config "$CONFIG_PATH" admin auth add-oauth ${lib.concatStringsSep " " oidcArgs} --secret "$OIDC_SECRET"
        echo "OIDC provider created successfully"
      fi
    '';
  }
