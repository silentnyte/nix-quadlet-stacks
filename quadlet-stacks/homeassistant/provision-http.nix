{
  config,
  lib,
  pkgs,
  stackCommon,
  ...
}:
with lib; let
  stack = "homeassistant";
  cfg = config.hmStacks.${stack};
  configDir = "${stackCommon.stacksConfigDir}/${stack}";

  provisionHttpScript = pkgs.writeShellApplication {
    name = "homeassistant-provision-http";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.jq
      pkgs.diffutils
    ];
    text = ''
      STORAGE_DIR="${configDir}/.storage"
      HTTP_STORAGE="$STORAGE_DIR/http"

      mkdir -p "$STORAGE_DIR"

      PROXIES_JSON='${builtins.toJSON cfg.trustedProxies}'

      if [ ! -f "$HTTP_STORAGE" ] || [ ! -s "$HTTP_STORAGE" ]; then
        jq -n --argjson proxies "$PROXIES_JSON" '{
          version: 1,
          minor_version: 1,
          key: "http",
          data: {
            use_x_forwarded_for: true,
            trusted_proxies: $proxies
          }
        }' > "$HTTP_STORAGE"
        chmod 644 "$HTTP_STORAGE"
      else
        TMP_FILE=$(mktemp "$STORAGE_DIR/http.tmp.XXXXXX")
        if jq --argjson proxies "$PROXIES_JSON" '
          if .data.stable != null then
            .data.stable.use_x_forwarded_for = true |
            .data.stable.trusted_proxies = ((.data.stable.trusted_proxies // []) + ($proxies - (.data.stable.trusted_proxies // []))) |
            (if .data.pending != null and (.data.pending | type == "object") then
              .data.pending.use_x_forwarded_for = true |
              .data.pending.trusted_proxies = ((.data.pending.trusted_proxies // []) + ($proxies - (.data.pending.trusted_proxies // [])))
            else . end) |
            del(.data.use_x_forwarded_for, .data.trusted_proxies)
          else
            .data = (.data // {}) |
            .data.use_x_forwarded_for = true |
            .data.trusted_proxies = ((.data.trusted_proxies // []) + ($proxies - (.data.trusted_proxies // [])))
          end
        ' "$HTTP_STORAGE" > "$TMP_FILE"; then
          if ! cmp -s "$HTTP_STORAGE" "$TMP_FILE"; then
            mv "$TMP_FILE" "$HTTP_STORAGE"
            chmod 644 "$HTTP_STORAGE"
          else
            rm -f "$TMP_FILE"
          fi
        else
          rm -f "$TMP_FILE"
        fi
      fi
    '';
  };
in {
  options.hmStacks.${stack} = {
    trustedProxies = mkOption {
      type = types.listOf types.str;
      default =
        [
          "127.0.0.1/32"
          "::1/128"
          "${config.hmStacks.traefik.network.subnet}.0/24"
        ]
        ++ optional (stackCommon.hostIP != null && stackCommon.hostIP != "" && stackCommon.hostIP != "127.0.0.1") "${stackCommon.hostIP}/32";
      defaultText = literalExpression ''[ "127.0.0.1/32" "::1/128" "''${config.hmStacks.traefik.network.subnet}.0/24" ]'';
      description = "List of trusted reverse proxy IP addresses or subnets (in CIDR notation) to allow in Home Assistant's HTTP configuration (`.storage/http`).";
    };
  };

  config = mkIf (cfg.enable && cfg.trustedProxies != []) {
    virtualisation.quadlet.containers.${stack}.serviceConfig.ExecStartPre = [
      (getExe provisionHttpScript)
    ];
  };
}
