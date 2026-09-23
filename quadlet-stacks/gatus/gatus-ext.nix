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
      default = "\n${defaultDescription} on ${systemInfo.hostName or "unknown-host"}";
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
  };

  mkEndpointOptions = {
    stackMetadata ? {
      displayName = "";
      group = null;
    },
  }: {
    displayName = mkOption {
      type = types.str;
      default = stackMetadata.displayName;
      description = "Display name of the endpoint shown in Gatus.";
    };

    baseUrl = mkOption {
      type = types.str;
      description = ''
        Base URL for this endpoint.
        Defaults to traefik-ext.internalUrl if traefik is enabled, otherwise empty.
      '';
    };

    endpoint = mkOption {
      type = types.str;
      default = "";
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
      default = stackMetadata.group;
      description = ''
        Optional group to categorise this endpoint in the Gatus UI.
        If null no group label is emitted.
      '';
    };

    interval = mkOption {
      type = types.str;
      default = "5m";
      description = ''
        How often Gatus checks this endpoint (e.g. "30s", "5m").
      '';
    };

    conditions = mkOption {
      type = types.listOf types.str;
      default = ["[STATUS] == 200"];
      description = ''
        List of Gatus condition expressions that must all pass for
        the endpoint to be considered healthy.
        <https://gatus.io/docs/conditions>
      '';
    };

    alerts = mkOption {
      type = types.listOf (types.submodule {
        options = mkAlertOptions {defaultDescription = stackMetadata.displayName;};
      });
      default =
        if outerConfig.hmStacks.common.ntfyUrl != null
        then [{type = "ntfy";}]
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
  }: let
    traefikExt = config.traefik-ext or {enable = false;};
  in {
    options.gatus-ext =
      {
        enable = mkOption {
          type = types.bool;
          default = false;
          description = "Enable Gatus health-check endpoint for this container.";
        };

        extraEndpoints = mkOption {
          type = types.listOf (types.submodule ({config, ...}: {
            options = mkEndpointOptions {}; # default name to empty, must be specified
            config = {
              baseUrl = mkDefault (
                if traefikExt.enable or false
                then traefikExt.internalUrl
                else ""
              );
              url = mkDefault (
                if config.baseUrl != ""
                then "${config.baseUrl}${config.endpoint}"
                else throw "gatus-ext: container '${name}', extraEndpoint '${config.displayName}' requires a valid URL. traefik-ext is disabled, you must manually set 'baseUrl' or 'url'."
              );
            };
          }));
          default = [];
          description = "Additional Gatus endpoints for this container.";
        };
      }
      // (mkEndpointOptions {
        inherit (config) stackMetadata;
      });

    config = mkIf config.gatus-ext.enable {
      gatus-ext.baseUrl = mkDefault (
        if traefikExt.enable or false
        then traefikExt.internalUrl
        else ""
      );
      gatus-ext.url = mkDefault (
        if config.gatus-ext.baseUrl != ""
        then "${config.gatus-ext.baseUrl}${config.gatus-ext.endpoint}"
        else throw "gatus-ext: container '${name}' requires a valid URL. traefik-ext is disabled, you must manually set 'baseUrl' or 'url'."
      );
    };
  };
in {
  options.virtualisation.quadlet.containers = mkOption {
    type = types.attrsOf (types.submodule gatusContainerOptions);
  };
}
