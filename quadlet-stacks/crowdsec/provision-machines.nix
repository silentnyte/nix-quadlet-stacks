{
  lib,
  pkgs,
  stack,
  machines,
}: let
  provisionLoop = lib.concatStringsSep "\n" (lib.mapAttrsToList (username: passwordFile: ''
      provision_machine ${lib.escapeShellArg username} ${lib.escapeShellArg passwordFile}
    '')
    machines);
in
  pkgs.writeShellApplication {
    name = "crowdsec-provision-machines";
    runtimeInputs = with pkgs; [
      podman
      coreutils
    ];
    bashOptions = [
      "errexit"
      "nounset"
      "pipefail"
    ];
    text = ''
      CONTAINER_NAME="${stack}"

      provision_machine() {
        local username="$1"
        local password_file="$2"

        # Read the password inside the container so it never appears in host process argv
        podman exec "$CONTAINER_NAME" sh -eu -c '
          pw=$(cat "$2")
          exec cscli machines add "$1" --password "$pw" -f /dev/null --force
        ' sh "$username" "$password_file"
        echo "CrowdSec LAPI machine '$username' provisioned."
      }

      echo "Waiting for CrowdSec ($CONTAINER_NAME) LAPI to become ready..."
      READY=false
      for _ in {1..90}; do
        if podman exec "$CONTAINER_NAME" cscli lapi status >/dev/null 2>&1; then
          READY=true
          break
        fi
        sleep 1
      done

      if [ "$READY" != "true" ]; then
        echo "Error: Timed out waiting for CrowdSec ($CONTAINER_NAME) LAPI to become ready." >&2
        exit 1
      fi

      ${provisionLoop}
    '';
  }
