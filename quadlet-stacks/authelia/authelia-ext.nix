# ==============================================================================
# AUTHELIA-EXT CONTRACT
# ------------------------------------------------------------------------------
# Input:  virtualisation.quadlet.containers.<name>.authelia-ext.enable = true
#         (Explicit opt-in toggle; not auto-populated by `meta`)
# Output: Injects Authelia forwardAuth into Traefik routing middleware:
#         - traefik-ext.extraMiddleware = [ "authelia" ]
#         Protects the container route behind Authelia SSO authentication.
# See ARCHITECTURE.md for complete mapping and mechanics.
# ==============================================================================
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
        description = ''
          Enable Authelia ForwardAuth protection for this container.
          When true, automatically appends "authelia" to traefik-ext.extraMiddleware.
        '';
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
