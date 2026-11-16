# ==============================================================================
# SOCKET-PROXY-EXT CONTRACT
# ------------------------------------------------------------------------------
# Input:  virtualisation.quadlet.containers.<name>.socket-proxy-ext
#         - meta.socketProxy -> triggers socket-proxy-ext.enable
# Output: Configures secure Docker/Podman socket access for the container:
#         - When useProxy = true:
#           - Injects `containerConfig.networks = [ "socket-proxy" ]` (standalone only)
#           - Generates `socket-proxy.allow.<method>` labels for Wollomatic socket proxy
#           - Exposes read-only `socketHost = "tcp://socket-proxy:2375"`
#         - When useProxy = false:
#           - Injects host socket mount into `containerConfig.volumes`:
#             "${config.hmStacks.common.socketLocation}:${targetLocation}:ro"
#           - Exposes read-only `socketHost = "unix://${targetLocation}"`
# ==============================================================================
{
  config,
  lib,
  ...
}:
with lib; let
  outerConfig = config;
  contatinersCfg = outerConfig.virtualisation.quadlet.containers;
  socketProxyCfg = outerConfig.hmStacks.socket-proxy or {};
  sections = outerConfig.hmStacks.socket-proxy.sections or (import ./sections.nix);

  httpMethods = ["GET" "HEAD" "POST" "PUT" "DELETE"];

  # First pattern per method is unnumbered, the rest are numbered with a dot (.1, .2, ...)
  mkMethodLabels = method: patterns:
    assert elem method httpMethods || throw "socket-proxy-ext.permissions: unknown HTTP method '${method}', expected one of ${concatStringsSep ", " httpMethods}";
      imap1 (
        idx: pattern: {
          name = "socket-proxy.allow.${toLower method}${optionalString (idx > 1) ".${toString (idx - 1)}"}";
          value = pattern;
        }
      )
      patterns;

  mkLabels = permissions:
    listToAttrs (
      concatLists (mapAttrsToList mkMethodLabels permissions)
    );

  socketProxyContainerOptions = {config, ...}: let
    cfg = config.socket-proxy-ext;
    isNotPod = config.containerConfig.pod or null == null || config.containerConfig.pod == "";

    basePermissions = {
      GET = [sections.version sections.ping];
      HEAD = [sections.ping];
    };

    mergedPermissions = zipAttrsWith (_name: values: unique (concatLists values)) [
      basePermissions
      cfg.permissions
    ];
  in {
    options.socket-proxy-ext = {
      enable = mkOption {
        type = types.bool;
        default = config.meta.socketProxy;
        description = ''
          Whether this container requires Docker/Podman socket access.
          Defaults to `meta.socketProxy`.
        '';
      };

      useProxy = mkOption {
        type = types.bool;
        default = socketProxyCfg.enable or false;
        description = ''
          Whether to route socket requests through the socket-proxy container.
          Defaults to true when the socket-proxy stack is enabled.
        '';
      };

      targetLocation = mkOption {
        type = types.str;
        default = "/var/run/docker.sock";
        description = ''
          Path inside the container where the socket is mounted when not using the proxy.
        '';
      };

      socketHost = mkOption {
        type = types.str;
        readOnly = true;
        visible = false;
        default =
          if cfg.useProxy
          then "tcp://socket-proxy:${toString (contatinersCfg.socket-proxy.meta.port or 2375)}"
          else "unix://${cfg.targetLocation}";
        description = ''
          Computed socket host URL/path for environment variables and config files.
        '';
      };

      permissions = mkOption {
        type = types.attrsOf (types.listOf types.str);
        default = {};
        description = ''
          Regex allowlists for socket-proxy access, one list per HTTP method.
          Generates labels for wollomatic/socket-proxy, e.g. `socket-proxy.allow.get`.
        '';
        example = literalExpression ''
          {
            GET = [ config.hmStacks.socket-proxy.sections.containers ];
          }
        '';
      };
    };

    config = mkIf cfg.enable {
      # Direct socket mount when NOT using proxy
      containerConfig.volumes = mkIf (!cfg.useProxy) [
        "${outerConfig.hmStacks.common.socketLocation}:${cfg.targetLocation}:ro"
      ];

      # Add to socket-proxy network and generate labels when using proxy (standalone only)
      containerConfig.networks = mkIf (cfg.useProxy && isNotPod) [
        "socket-proxy"
      ];

      containerConfig.labels = mkIf cfg.useProxy (mkLabels mergedPermissions);

      unitConfig.Wants = mkIf cfg.useProxy [
        "socket-proxy.service"
      ];
      unitConfig.After = mkIf cfg.useProxy [
        "socket-proxy.service"
      ];
    };
  };
in {
  options.virtualisation.quadlet.containers = mkOption {
    type = types.attrsOf (types.submodule socketProxyContainerOptions);
  };

  config = {
    assertions = flatten (mapAttrsToList (
        name: container:
          optional (container.socket-proxy-ext.enable && container.socket-proxy-ext.useProxy && !(socketProxyCfg.enable or false)) {
            assertion = false;
            message = "Container '${name}' has socket-proxy-ext.useProxy enabled, but the 'socket-proxy' stack is not enabled.";
          }
      )
      contatinersCfg);

    # Warn loudly whenever a container falls back to mounting the raw host socket
    warnings = flatten (mapAttrsToList (
        name: container:
          optional (container.socket-proxy-ext.enable && !container.socket-proxy-ext.useProxy)
          "Container '${name}' has socket-proxy-ext enabled with useProxy = false; mounting raw host Podman socket directly (full container API access)."
      )
      contatinersCfg);
  };
}
