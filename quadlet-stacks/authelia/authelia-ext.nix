{
  lib,
  config,
  ...
}:
with lib; let
  autheliaEnable = config.hmStacks.authelia.enable or false;

  # Submodule configuration for Authelia extension
  autheliaContainerOptions = {config, ...}: let
    cfg = config.authelia-ext;
  in {
    options.authelia-ext = {
      enable = mkOption {
        type = types.bool;
        default = false;
        description = "Enable Authelia ForwardAuth protection for this container";
      };
    };

    config = mkIf (autheliaEnable && cfg.enable) {
      traefik-ext.extraMiddleware = ["authelia"];
    };
  };
in {
  options.virtualisation.quadlet.containers = mkOption {
    type = types.attrsOf (types.submodule autheliaContainerOptions);
  };
}
