# ==============================================================================
# DYNACAT-EXT CONTRACT
# ------------------------------------------------------------------------------
# Input:  virtualisation.quadlet.containers.<name>.dynacat-ext
#         - meta.group        -> dynacat-ext.category (or inherited from parent)
#         - meta.displayName  -> dynacat-ext.name
#         - meta.icon         -> dynacat-ext.icon
#         - meta.description  -> dynacat-ext.description
#         - meta.parent       -> dynacat-ext.parent
#         - meta.externalUrl  -> dynacat-ext.url (when meta.port != "")
# Output: Collects container metrics and status into Dynacat dashboard widgets
#         grouped by category, connecting via socket-proxy or local socket.
# See ARCHITECTURE.md for complete mapping and mechanics.
# ==============================================================================
{
  config,
  lib,
  pkgs,
  stackCommon,
  ...
}:
with lib; let
  stack = "dynacat";
  cfg = config.hmStacks.${stack} or {};
  systemConfig = config;
  yaml = pkgs.formats.yaml {};

  dynacatContainers =
    filterAttrs (
      _k: c:
        (c.dynacat-ext.enable or false)
        && (c.dynacat-ext.category or null) != null
    )
    systemConfig.virtualisation.quadlet.containers;

  groupByCategory = attrs:
    builtins.foldl' (
      acc: name: let
        value = attrs.${name}.dynacat-ext;
        inherit (value) category;
        containerAttrs =
          filterAttrs (_: v: v != null && v != "")
          (removeAttrs value ["enable"]);
      in
        acc
        // {
          ${category} =
            (acc.${category} or {})
            // {
              ${name} = containerAttrs;
            };
        }
    ) {} (builtins.attrNames attrs);

  widgets =
    mapAttrsToList (category: containerAttrs: {
      type = "docker-containers";
      title = category;
      inherit category;
      sock-path =
        if systemConfig.virtualisation.quadlet.containers ? dynacat
        then systemConfig.virtualisation.quadlet.containers.dynacat.socket-proxy-ext.socketHost
        else systemConfig.hmStacks.socket-proxy.address;
      containers = containerAttrs;
      running-only = false;
      hide-by-default = false;
      cache = "30s";
    })
    (groupByCategory dynacatContainers);

  dynacatContainerOptions = {config, ...}: let
    resolvedParent =
      if config.meta.parent == null
      then null
      else if systemConfig.virtualisation.quadlet.containers ? ${config.meta.parent}
      then config.meta.parent
      else if systemConfig.virtualisation.quadlet.containers ? "${config.meta.parent}-main"
      then "${config.meta.parent}-main"
      else config.meta.parent;
  in {
    options.dynacat-ext = mkOption {
      type = types.submodule {
        freeformType = yaml.type;
        options = {
          enable = mkOption {
            type = types.bool;
            default = true;
            description = "Enable Dynacat dashboard integration for this container.";
          };

          category = mkOption {
            type = types.nullOr types.str;
            default =
              if resolvedParent != null && (systemConfig.virtualisation.quadlet.containers ? ${resolvedParent})
              then systemConfig.virtualisation.quadlet.containers.${resolvedParent}.dynacat-ext.category
              else config.meta.group;
            description = "The category under which the service will be listed on the dashboard.";
          };

          parent = mkOption {
            type = types.nullOr types.str;
            default = resolvedParent;
            description = "Parent container name for grouping under a parent in Dynacat.";
          };

          name = mkOption {
            type = types.str;
            default = config.meta.displayName;
            defaultText = literalExpression "config.meta.displayName";
            description = "The name of the service as it will be displayed on the dashboard.";
          };

          url = mkOption {
            type = types.str;
            default =
              if config.meta.port != ""
              then config.meta.externalUrl
              else "";
            defaultText = literalExpression ''if config.meta.port != "" then config.meta.externalUrl else ""'';
            description = "The URL of the service. Defaults to meta.externalUrl if port is set.";
          };

          icon = mkOption {
            type = types.nullOr types.str;
            default =
              if config.meta.icon != ""
              then config.meta.icon
              else null;
            description = "Icon identifier for the container.";
          };

          description = mkOption {
            type = types.nullOr types.str;
            default =
              if config.meta.description != ""
              then config.meta.description
              else null;
            description = "Description of the service.";
          };
        };
      };
      default = {};
      description = ''
        Settings for the Dynacat dashboard service integration.

        See <https://dynacat.artur.zone/#docker-containers>.
      '';
    };
  };
in {
  options.virtualisation.quadlet.containers = mkOption {
    type = types.attrsOf (types.submodule dynacatContainerOptions);
  };

  config = mkIf ((cfg.enable or false) && widgets != []) {
    hmStacks.${stack}.pages.${stackCommon.systemName} = {
      rank = mkDefault 100;
      columns.center = {
        size = mkDefault "full";
        rank = mkDefault 1000;
        widgets = mkDefault widgets;
      };
    };
  };
}
