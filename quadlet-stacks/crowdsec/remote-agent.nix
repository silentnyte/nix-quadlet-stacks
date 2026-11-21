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
      description = "Path to the LAPI key file for TLS authentication.";
    };

    lapiCert = mkOption {
      type = types.nullOr types.path;
      default = null;
      description = "Path to the LAPI certificate file for TLS authentication.";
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

        stack-secrets = mkMerge [
          (mkIf (cfg.remoteAgent.lapiKey != null) {
            "lapi_key" = {
              source = cfg.remoteAgent.lapiKey;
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
            USE_TLS = boolToString (cfg.lapiScheme == "https");
            LOCAL_API_URL = "${cfg.lapiScheme}://${cfg.lapiHost}";
          };
        };
      };
    })
  ];
}
