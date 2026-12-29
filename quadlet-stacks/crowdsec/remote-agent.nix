{
  config,
  lib,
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

    lapiKey = mkOption {
      type = types.nullOr types.path;
      default = null;
      description = "Path to the LAPI TLS server private key file (`LAPI_KEY_FILE`).";
    };
  };

  config = mkMerge [
    (mkIf (!cfg.enable) {
      # Prevent remoteAgent-gated config from activating when the parent crowdsec stack is disabled
      hmStacks.crowdsec.remoteAgent.enable = mkForce false;
    })

    (mkIf cfg.remoteAgent.enable {
      virtualisation.quadlet.containers.${stack} = {
        unitConfig = {
          Wants = ["wait-for-crowdsec.service"];
          After = ["wait-for-crowdsec.service"];
        };

        stack-secrets = mkIf (cfg.remoteAgent.lapiKey != null) {
          "lapi_key" = {
            source = cfg.remoteAgent.lapiKey;
          };
        };

        containerConfig = {
          environments =
            {
              DISABLE_LOCAL_API = "true";
              USE_TLS = boolToString (cfg.lapiScheme == "https");
              LOCAL_API_URL = "${cfg.lapiScheme}://${cfg.lapiHost}";
            }
            // optionalAttrs (cfg.remoteAgent.lapiKey != null) {
              LAPI_KEY_FILE = "/run/secrets/lapi_key";
            };
        };
      };
    })
  ];
}
