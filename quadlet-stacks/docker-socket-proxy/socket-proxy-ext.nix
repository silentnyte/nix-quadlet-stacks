# ==============================================================================
# SOCKET-PROXY-EXT CONTRACT
# ------------------------------------------------------------------------------
# Input:  virtualisation.quadlet.containers.<name>.socket-proxy-ext
#         - meta.socketProxy -> triggers socket-proxy-ext.enable
# Output: Configures secure Docker/Podman socket access for the container:
#         - When useProxy = true:
#           - Injects `containerConfig.networks = [ "docker-socket-proxy" ]` (standalone only)
#           - Exposes read-only `socketHost = "tcp://docker-socket-proxy:2375"`
#         - When useProxy = false:
#           - Injects host socket mount into `containerConfig.volumes`:
#             "${config.hmStacks.common.socketLocation}:${targetLocation}:ro"
#           - Exposes read-only `socketHost = "unix://${targetLocation}"`
# See ARCHITECTURE.md for complete mapping and mechanics.
# ==============================================================================
{
  config,
  lib,
  ...
}:
with lib; let
  outerConfig = config;
  socketProxyCfg = outerConfig.hmStacks.docker-socket-proxy or {};

  socketProxyContainerOptions = {config, ...}: let
    cfg = config.socket-proxy-ext;
    isNotPod = config.containerConfig.pod or null == null || config.containerConfig.pod == "";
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
          Whether to route socket requests through the docker-socket-proxy container.
          Defaults to true when the docker-socket-proxy stack is enabled.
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
        default =
          if cfg.useProxy
          then "tcp://docker-socket-proxy:2375"
          else "unix://${cfg.targetLocation}";
        description = ''
          Computed socket host URL/path for environment variables and config files.
        '';
      };
    };

    config = mkIf cfg.enable {
      # Direct socket mount when NOT using proxy
      containerConfig.volumes = mkIf (!cfg.useProxy) [
        "${outerConfig.hmStacks.common.socketLocation}:${cfg.targetLocation}:ro"
      ];

      # Add to socket-proxy network when using proxy (standalone only)
      containerConfig.networks = mkIf (cfg.useProxy && isNotPod) [
        "docker-socket-proxy"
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
            message = "Container '${name}' has socket-proxy-ext.useProxy enabled, but the 'docker-socket-proxy' stack is not enabled.";
          }
      )
      outerConfig.virtualisation.quadlet.containers);
  };
}
