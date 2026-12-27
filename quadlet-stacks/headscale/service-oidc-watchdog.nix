{
  config,
  lib,
  pkgs,
  stackCommon,
  ...
}:
with lib; let
  stack = "headscale";
  cfg = config.hmStacks.${stack};
in {
  config = mkIf (cfg.enable && cfg.oidc.enable) {
    systemd.user.services.headscale-oidc-watchdog = {
      Unit = {
        Description = "Headscale OIDC Post-Mesh Recovery Watchdog";
        After = ["headscale.service"];
        Wants = ["headscale.service"];
      };
      Service = {
        Type = "oneshot";
        ExecStart = pkgs.writeShellScript "headscale-oidc-watchdog" ''
          export PATH=${makeBinPath [pkgs.curl pkgs.coreutils pkgs.systemd]}:$PATH
          AUTH_URL="${
            if stackCommon.authUrl != null
            then stackCommon.authUrl
            else "https://auth.${
              if config.hmStacks.traefik.enable
              then config.hmStacks.traefik.domain
              else stackCommon.domain
            }"
          }"
          DOMAIN="${
            if config.hmStacks.traefik.enable
            then config.hmStacks.traefik.domain
            else stackCommon.domain
          }"

          echo "Waiting for Authelia ($AUTH_URL/.well-known/openid-configuration)..."
          i=0
          while [ $i -lt 30 ]; do
            if curl -skfL --connect-timeout 2 --max-time 3 "$AUTH_URL/.well-known/openid-configuration" >/dev/null 2>&1; then
              echo "Authelia is reachable over mesh."
              break
            fi
            i=$((i + 1))
            sleep 2
          done

          if [ $i -ge 30 ]; then
            echo "Timeout waiting for Authelia; skipping Headscale restart."
            exit 0
          fi

          # Probe /oidc/callback on Headscale via Traefik.
          # When OIDC is active, /oidc/callback is mounted and returns HTTP 400.
          # When OIDC fell back to CLI at boot, /oidc/callback is unmounted and returns HTTP 404.
          STATUS=$(curl -sk -o /dev/null -w "%{http_code}" --resolve "hs.$DOMAIN:443:127.0.0.1" "https://hs.$DOMAIN/oidc/callback" || true)
          if [ "$STATUS" = "404" ]; then
            echo "Headscale OIDC is inactive (HTTP 404 on /oidc/callback). Restarting headscale now that Authelia is reachable..."
            systemctl --user restart headscale.service
          else
            echo "Headscale OIDC is active (HTTP $STATUS on /oidc/callback). No restart needed."
          fi
        '';
      };
      Install = {
        WantedBy = ["default.target"];
      };
    };
  };
}
