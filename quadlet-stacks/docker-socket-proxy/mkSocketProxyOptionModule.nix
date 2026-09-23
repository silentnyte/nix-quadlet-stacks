{
  stack,
  container ? stack,
  targetLocation ? "/var/run/docker.sock",
}: {
  config,
  lib,
  ...
}:
with lib; let
  stackCfg = config.hmStacks.${stack};
  socketProxyCfg = config.hmStacks.docker-socket-proxy or {};
in {
  options.hmStacks.${stack} = {
    useSocketProxy = mkOption {
      type = types.bool;
      default = socketProxyCfg.enable or false;
      defaultText = literalExpression ''config.hmStacks.docker-socket-proxy.enable'';
      description = ''
        Whether to access the Podman socket through the read-only proxy for the ${stack} stack.
        Will be enabled by default if the 'docker-socket-proxy' stack is enabled.
      '';
    };

    socketHost = mkOption {
      type = types.str;
      readOnly = true;
      description = "Computed socket host for environment variables";
      default =
        if stackCfg.useSocketProxy
        then "tcp://docker-socket-proxy:2375"
        else "unix://${targetLocation}";
    };
  };

  config = mkIf stackCfg.enable {
    assertions = [
      {
        assertion = !stackCfg.useSocketProxy || (socketProxyCfg.enable or false);
        message = "The option 'hmStacks.${stack}.useSocketProxy' is set to true, but the 'docker-socket-proxy' stack is not enabled.";
      }
    ];

    virtualisation.quadlet.containers.${container} = {
      # Direct socket mount when NOT using proxy
      containerConfig.volumes = mkIf (!stackCfg.useSocketProxy) [
        "${config.hmStacks.common.socketLocation}:${targetLocation}:ro"
      ];

      # Add to socket-proxy network when using proxy
      containerConfig.networks = mkIf stackCfg.useSocketProxy (mkDefault [
        "docker-socket-proxy"
      ]);
    };
  };
}
