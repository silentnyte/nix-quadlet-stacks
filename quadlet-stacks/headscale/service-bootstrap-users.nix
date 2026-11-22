{
  config,
  lib,
  pkgs,
  ...
}:
with lib; let
  stack = "headscale";
  cfg = config.hmStacks.${stack};

  validateUser = u:
    assert assertMsg (builtins.match "[a-z0-9][a-z0-9._-]*" u != null)
    "hmStacks.headscale.bootstrapUsers: invalid Headscale username '${u}' (must match [a-z0-9][a-z0-9._-]*)"; u;

  validatedUsers = map validateUser cfg.bootstrapUsers;
in {
  config = mkIf (cfg.enable && validatedUsers != []) {
    systemd.user.services.headscale-bootstrap-users = {
      Unit = {
        Description = "Headscale Declarative Guest User Provisioner";
        After =
          ["headscale.service"]
          ++ optional cfg.oidc.enable "headscale-oidc-watchdog.service";
        Wants = ["headscale.service"];
      };
      Service = {
        Type = "oneshot";
        ExecStart = pkgs.writeShellScript "headscale-bootstrap-users" ''
          set -euo pipefail
          export PATH="/run/wrappers/bin:/run/current-system/sw/bin:${makeBinPath [pkgs.podman pkgs.jq pkgs.gnugrep pkgs.coreutils]}:$PATH"

          # Wait for Headscale container to be running and its CLI/SQLite DB responsive
          wait_for_headscale() {
            local i=0
            local json=""
            while [ $i -lt 30 ]; do
              if [ "$(podman inspect -f '{{.State.Running}}' headscale 2>/dev/null || true)" = "true" ] \
                && json=$(podman exec headscale headscale users list -o json 2>/dev/null); then
                printf '%s' "$json"
                return 0
              fi
              i=$((i + 1))
              sleep 2
            done
            return 1
          }

          if ! existing_json=$(wait_for_headscale); then
            echo "Headscale CLI unavailable after timeout; skipping user bootstrap." >&2
            exit 1
          fi

          existing_users=$(printf '%s' "$existing_json" | jq -r '.[]?.name // empty')

          for user in ${concatStringsSep " " (map escapeShellArg validatedUsers)}; do
            if printf '%s\n' "$existing_users" | grep -Fxq "$user"; then
              echo "Headscale user '$user' already exists."
            else
              echo "Creating Headscale guest user '$user'..."
              if ! podman exec headscale headscale users create "$user"; then
                # Retry once in case headscale.service restarted mid-run (e.g. OIDC recovery)
                existing_json=$(wait_for_headscale)
                existing_users=$(printf '%s' "$existing_json" | jq -r '.[]?.name // empty')
                if ! printf '%s\n' "$existing_users" | grep -Fxq "$user"; then
                  podman exec headscale headscale users create "$user"
                fi
              fi
            fi
          done
        '';
      };
      Install = {
        WantedBy = ["default.target"];
      };
    };
  };
}
