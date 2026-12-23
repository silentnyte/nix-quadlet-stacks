# ==============================================================================
# GATUS-EXT CONTRACT
# ------------------------------------------------------------------------------
# Input:  virtualisation.quadlet.containers.<name>.gatus-ext
#         - meta.healthPath       -> triggers gatus-ext.enable (when != "") and sets endpoint
#         - meta.internalUrl      -> sets gatus-ext.baseUrl
#         - meta.healthConditions -> sets gatus-ext.conditions
#         - meta.displayName     -> sets gatus-ext.displayName
#         - meta.group           -> sets gatus-ext.group
# Output: Generates dynamic HTTP health-check endpoints collected into Gatus:
#         - Target: "${baseUrl}${endpoint}" (defaults to meta.internalUrl + meta.healthPath)
#         - Conditions: evaluated expressions (e.g. "[STATUS] == 200")
#         - Alerts: automatic ntfy notifications on failure / recovery
# See ARCHITECTURE.md for complete mapping and mechanics.
# ==============================================================================
{
  lib,
  config,
  systemInfo,
  ...
}:
with lib; let
  outerConfig = config;
  mkAlertOptions = {defaultDescription}: {
    type = mkOption {
      type = types.str;
      default = "ntfy";
      description = "Alerting provider type (e.g. \"ntfy\", \"slack\").";
    };
    description = mkOption {
      type = types.str;
      default = "\n${defaultDescription} (${systemInfo.hostName or "unknown-host"})";
      description = "Human-readable description sent with the alert.";
    };
    failureThreshold = mkOption {
      type = types.nullOr types.int;
      default = null;
      description = ''
        Number of consecutive failures before an alert fires.
        null falls back to the provider's default-alert.
      '';
    };
    sendOnResolved = mkOption {
      type = types.nullOr types.bool;
      default = null;
      description = ''
        Whether to send an alert when the endpoint recovers.
        null falls back to the provider's default-alert.
      '';
    };
    providerOverride = mkOption {
      type = types.attrsOf types.anything;
      default = {};
      description = "Provider-specific override fields (e.g., `topic`, `priority`) emitted as `provider-override`.";
    };
  };

  mkEndpointOptions = {
    meta ? {
      displayName = "";
      group = null;
    },
    defaultAlertDescription ? meta.displayName,
  }: {
    displayName = mkOption {
      type = types.str;
      default = meta.displayName;
      description = "Display name of the endpoint shown in Gatus.";
    };

    baseUrl = mkOption {
      type = types.str;
      default = meta.internalUrl or "";
      description = ''
        Base URL for this endpoint.
        Defaults to meta.internalUrl.
      '';
    };

    endpoint = mkOption {
      type = types.str;
      default = meta.healthPath or "";
      description = ''
        Path appended to the base internal URL (e.g. "/api/health").
        Only applies when automatically assembling the URL from baseUrl.
      '';
    };

    url = mkOption {
      type = types.str;
      description = ''
        Complete URL that Gatus will probe.
        Defaults to baseUrl + endpoint.
      '';
    };

    group = mkOption {
      type = types.nullOr types.str;
      default = meta.group;
      description = ''
        Optional group to categorise this endpoint in the Gatus UI.
        If null no group label is emitted.
      '';
    };

    interval = mkOption {
      type = types.str;
      default = "2m";
      description = ''
        How often Gatus checks this endpoint (e.g. "30s", "2m", "5m").
      '';
    };

    conditions = mkOption {
      type = types.listOf types.str;
      default = meta.healthConditions or ["[STATUS] == 200"];
      description = ''
        List of Gatus condition expressions that must all pass for
        the endpoint to be considered healthy.
        <https://gatus.io/docs/conditions>
      '';
    };

    alerts = mkOption {
      type = types.listOf (types.submodule {
        options = mkAlertOptions {defaultDescription = defaultAlertDescription;};
      });
      default = let
        gatusTier = meta.gatusAlertTier or 4;
        tierTopic =
          if gatusTier == 5
          then "alerts-urgent"
          else if gatusTier == 4
          then "alerts-high"
          else "alerts-default";
      in
        if outerConfig.hmStacks.common.ntfyUrl != null
        then [
          {
            type = "ntfy";
            providerOverride = {
              topic = tierTopic;
              priority = gatusTier;
            };
          }
        ]
        else [];
      description = ''
        List of alert configurations for this endpoint.
        Each entry maps to one entry in the Gatus endpoint `alerts` list.
        <https://gatus.io/docs/alerting-getting-started>
      '';
    };

    extraConfig = mkOption {
      type = types.attrsOf types.anything;
      default = {};
      description = ''
        Arbitrary extra fields merged into the generated endpoint
        attrset, passed verbatim to the Gatus YAML.  Use this for
        options not yet exposed as dedicated sub-options (e.g.
        `client`, `dns`, `ssh`, `body`, `headers`, …).
      '';
    };
  };

  # Submodule configuration for Gatus extension
  gatusContainerOptions = {
    name,
    config,
    ...
  }: {
    options.gatus-ext =
      {
        enable = mkOption {
          type = types.bool;
          default = config.meta.healthPath != "";
          description = "Enable Gatus health-check endpoint for this container.";
        };

        extraEndpoints = mkOption {
          type = types.listOf (types.submodule ({config, ...}: {
            options = mkEndpointOptions {
              defaultAlertDescription = config.displayName;
            }; # default name to empty, must be specified
            config = {
              baseUrl = mkDefault config.meta.internalUrl;
              url = mkDefault (
                if config.baseUrl != ""
                then "${config.baseUrl}${config.endpoint}"
                else throw "gatus-ext: container '${name}', extraEndpoint '${config.displayName}' requires a valid URL."
              );
            };
          }));
          default = [];
          description = "Additional Gatus endpoints for this container.";
        };
      }
      // (mkEndpointOptions {
        inherit (config) meta;
      });

    config = mkIf config.gatus-ext.enable {
      gatus-ext.url = mkDefault (
        if config.gatus-ext.baseUrl != ""
        then "${config.gatus-ext.baseUrl}${config.gatus-ext.endpoint}"
        else throw "gatus-ext: container '${name}' requires a valid URL. Please set meta.port or gatus-ext.baseUrl/url."
      );
    };
  };
in {
  options.virtualisation.quadlet.containers = mkOption {
    type = types.attrsOf (types.submodule gatusContainerOptions);
  };
}
