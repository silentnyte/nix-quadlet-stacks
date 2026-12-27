{
  pkgs,
  lib,
  cfg,
  appCfg,
  stackMain,
}:
with lib; let
  userEntries =
    mapAttrsToList (name: path: {
      label = "user/${name}";
      endpoint = "/api/v1/user/actions/secrets/${name}";
      inherit path;
    })
    cfg.actionsSecrets.user;

  orgEntries = concatLists (
    mapAttrsToList (
      org: secrets:
        mapAttrsToList (name: path: {
          label = "org:${org}/${name}";
          endpoint = "/api/v1/orgs/${org}/actions/secrets/${name}";
          inherit path;
        })
        secrets
    )
    cfg.actionsSecrets.orgs
  );

  repoEntries = concatLists (
    mapAttrsToList (
      repo: secrets:
        mapAttrsToList (name: path: {
          label = "repo:${repo}/${name}";
          endpoint = "/api/v1/repos/${repo}/actions/secrets/${name}";
          inherit path;
        })
        secrets
    )
    cfg.actionsSecrets.repos
  );

  allEntries = userEntries ++ orgEntries ++ repoEntries;

  syncCommands =
    concatMapStringsSep "\n" (entry: ''
      sync_secret ${escapeShellArg entry.label} ${escapeShellArg entry.endpoint} ${escapeShellArg (toString entry.path)}
    '')
    allEntries;
in
  pkgs.writeShellApplication {
    name = "forgejo-provision-actions-secrets";
    runtimeInputs = with pkgs; [
      podman
      jq
      coreutils
    ];
    bashOptions = [
      "errexit"
      "nounset"
      "pipefail"
    ];
    text = ''
      CONTAINER_NAME="${stackMain}"
      BASE_URL="http://127.0.0.1:${appCfg.meta.port}"
      API_TOKEN_PATH=${escapeShellArg (toString cfg.actionsSecrets.apiToken)}

      # Wait for Forgejo HTTP API to become responsive (up to 30s)
      echo "Waiting for Forgejo ($CONTAINER_NAME) HTTP API to become ready..."
      READY=false
      for _ in {1..30}; do
        if podman exec -u git "$CONTAINER_NAME" curl -fsS -o /dev/null --connect-timeout 2 --max-time 3 --noproxy '*' "$BASE_URL/api/healthz" 2>/dev/null; then
          echo "Forgejo HTTP API is ready for Actions secrets provisioning."
          READY=true
          break
        fi
        sleep 1
      done

      if [ "$READY" != "true" ]; then
        echo "Error: Timed out waiting for Forgejo ($CONTAINER_NAME) HTTP API." >&2
        exit 1
      fi

      if [ ! -r "$API_TOKEN_PATH" ]; then
        echo "Error: Forgejo API token file is not readable: $API_TOKEN_PATH" >&2
        exit 1
      fi

      FORGEJO_API_TOKEN=$(tr -d '\r\n' < "$API_TOKEN_PATH")
      export FORGEJO_API_TOKEN

      sync_secret() {
        local label="$1"
        local endpoint="$2"
        local secret_file="$3"

        if [ ! -r "$secret_file" ]; then
          echo "Error: Secret file for '$label' is not readable: $secret_file" >&2
          return 1
        fi

        # Pass token via inherited env and payload via stdin so neither appears in process argv
        local err
        if ! err=$(
          jq -n --rawfile val "$secret_file" '{data: ($val | sub("\r?\n$"; ""))}' \
            | podman exec -i -u git -e FORGEJO_API_TOKEN "$CONTAINER_NAME" \
                sh -c 'body=$(curl -sS --connect-timeout 5 --max-time 15 --noproxy "*" -w "\n%{http_code}" -X PUT -H "Authorization: token ''${FORGEJO_API_TOKEN}" -H "Content-Type: application/json" --data-binary @- "$1") || exit; code=$(printf "%s" "$body" | tail -n1); if [ "$code" -lt 200 ] || [ "$code" -ge 300 ]; then printf "HTTP %s: %s\n" "$code" "$(printf "%s" "$body" | sed "\$d")" >&2; exit 1; fi' \
                _ "''${BASE_URL}''${endpoint}" 2>&1
        ); then
          echo "Error: Failed to sync Forgejo Actions secret '$label': $err" >&2
          return 1
        fi

        echo "Synced Forgejo Actions secret: $label"
      }

      ${syncCommands}
    '';
  }
