{
  config,
  lib,
  pkgs,
  ...
}:
with lib; let
  cfg = config.hmStacks.crowdsec;
  stack = "crowdsec";
in {
  options.hmStacks.crowdsec.remoteAgent = {
    enable = mkOption {
      type = types.bool;
      default = false;
      description = "Enable Remote Agent mode for CrowdSec. Disables local API.";
    };

    lapiKeyFile = mkOption {
      type = types.nullOr types.path;
      default = null;
      description = "Path to the LAPI key file for TLS authentication.";
    };

    lapiCertFile = mkOption {
      type = types.nullOr types.path;
      default = null;
      description = "Path to the LAPI certificate file for TLS authentication.";
    };
  };

  config = mkMerge [
    (mkIf (!cfg.enable) {
      hmStacks.crowdsec.remoteAgent.enable = mkForce false;
    })

    (mkIf cfg.remoteAgent.enable {
      systemd.user.services.wait-for-crowdsec-lapi = {
        Unit = {
          Description = "Wait for remote CrowdSec LAPI readiness";
          After = ["wait-for-dns.service"];
          Wants = ["wait-for-dns.service"];
        };
        Service = {
          Type = "oneshot";
          RemainAfterExit = true;
          ExecStart = pkgs.writeShellScript "wait-for-crowdsec-lapi" ''
            export PATH=${makeBinPath [pkgs.curl pkgs.coreutils]}:$PATH
            LAPI_URL="${cfg.lapiScheme}://${cfg.lapiHost}"
            echo "Waiting for remote LAPI at $LAPI_URL to be reachable..."
            i=0
            while [ $i -lt 60 ]; do
              if curl -skL "$LAPI_URL/v1/heartbeat" >/dev/null 2>&1 || curl -skL "$LAPI_URL" >/dev/null 2>&1; then
                echo "Remote LAPI is reachable."
                exit 0
              fi
              i=$((i+1))
              sleep 2
            done
            echo "Error: Remote LAPI at $LAPI_URL did not become ready after 120 seconds." >&2
            exit 1
          '';
        };
      };

      virtualisation.quadlet.containers.${stack} = {
        unitConfig = {
          Wants = ["wait-for-crowdsec-lapi.service"];
          After = ["wait-for-crowdsec-lapi.service"];
        };

        stack-secrets = mkMerge [
          (mkIf (cfg.remoteAgent.lapiKeyFile != null) {
            "lapi_key" = {
              source = cfg.remoteAgent.lapiKeyFile;
              type = "env";
              target = "LAPI_KEY_FILE";
            };

            # "lapi_cert" = {
            #   source = cfg.remoteAgent.lapiCertFile;
            #   type = "env";
            #   target = "LAPI_CERT_FILE";
            # };
          })
        ];

        containerConfig = {
          environments = {
            DISABLE_LOCAL_API = "true";
            USE_TLS = "false";
            LOCAL_API_URL = "${cfg.lapiScheme}://${cfg.lapiHost}";
          };
        };
      };
    })
  ];
}
