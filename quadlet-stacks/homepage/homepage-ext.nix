# ==============================================================================
# HOMEPAGE-EXT CONTRACT
# ------------------------------------------------------------------------------
# Input:  virtualisation.quadlet.containers.<name>.homepage-ext
#         - meta.port         -> triggers homepage-ext.enable (when != "")
#         - meta.group        -> sets homepage-ext.group
#         - meta.displayName  -> sets homepage-ext.displayName
#         - meta.icon         -> sets homepage-ext.icon
#         - meta.description  -> sets homepage-ext.description
#         - meta.externalUrl  -> sets homepage-ext.href
#         - meta.internalUrl  -> sets homepage-ext.widget.url
# Output: Injects Homepage service discovery labels into `containerConfig.labels`:
#         - homepage.group, homepage.name, homepage.icon, homepage.description
#         - homepage.href = meta.externalUrl
#         - Optional widget configuration (widget.type, widget.url, widget.key)
# See ARCHITECTURE.md for complete mapping and mechanics.
# ==============================================================================
{
  lib,
  config,
  ...
}:
with lib; let
  systemConfig = config;

  # Submodule configuration for Homepage extension
  homepageContainerOptions = {
    name,
    config,
    ...
  }: {
    options.homepage-ext = {
      enable = mkOption {
        type = types.bool;
        default = config.meta.port != "";
        description = "Enable Homepage integration for this container.";
      };

      group = mkOption {
        type = types.str;
        default = config.meta.group;
        description = "Group name for the service in Homepage.";
      };

      displayName = mkOption {
        type = types.str;
        default = config.meta.displayName;
        description = "Display name for the service in Homepage.";
      };

      icon = mkOption {
        type = types.str;
        default = config.meta.icon;
        description = "Icon name for the service (e.g., 'alloy.png').";
      };

      description = mkOption {
        type = types.str;
        default = config.meta.description;
        description = "Description of the service.";
      };

      href = mkOption {
        type = types.str;
        default = config.meta.externalUrl;
        description = ''
          URL for the service.
          Defaults to meta.externalUrl.
        '';
      };

      widget = mkOption {
        type = types.nullOr (
          types.submodule {
            options = {
              type = mkOption {
                type = types.str;
                description = "Widget type (e.g., 'prometheus', 'grafana', 'traefik')";
              };
              url = mkOption {
                type = types.str;
                default = config.meta.internalUrl;
                description = "Widget URL if different from service URL";
              };
              username = mkOption {
                type = types.str;
                default = "";
                description = "Widget username";
              };
              password = mkOption {
                type = types.str;
                default = "";
                description = "Widget password";
              };
            };
          }
        );
        default = null;
        description = "Homepage widget configuration";
      };

      hideVisitURL = mkOption {
        type = types.bool;
        default = false;
        description = "Hide the visit URL in Homepage for this service.";
      };
    };

    config = mkIf (config.homepage-ext.enable && (systemConfig.hmStacks.homepage.enable or false)) {
      containerConfig.labels = let
        # Determine href: explicit > meta.externalUrl > error/empty
        finalHref =
          if config.homepage-ext.href != ""
          then config.homepage-ext.href
          else throw "homepage-ext: container '${name}' href must be set if hideVisitURL is false";
      in
        {
          "homepage.group" = config.homepage-ext.group;
          "homepage.name" = config.homepage-ext.displayName;
          "homepage.icon" = config.homepage-ext.icon;
          "homepage.description" = config.homepage-ext.description;
        }
        // optionalAttrs (!config.homepage-ext.hideVisitURL) {
          "homepage.href" = finalHref;
        }
        // optionalAttrs (config.homepage-ext.widget != null) {
          "homepage.widget.type" = config.homepage-ext.widget.type;
        }
        // optionalAttrs (config.homepage-ext.widget != null && config.homepage-ext.widget.url != "") {
          "homepage.widget.url" = config.homepage-ext.widget.url;
        }
        // optionalAttrs (config.homepage-ext.widget != null && config.homepage-ext.widget.username != "") {
          "homepage.widget.username" = config.homepage-ext.widget.username;
        }
        // optionalAttrs (config.homepage-ext.widget != null && config.homepage-ext.widget.password != "") {
          "homepage.widget.password" = config.homepage-ext.widget.password;
        }
        // optionalAttrs config.homepage-ext.hideVisitURL {
          "homepage.hideVisitURL" = "true";
        };
    };
  };
in {
  options.virtualisation.quadlet.containers = mkOption {
    type = types.attrsOf (types.submodule homepageContainerOptions);
  };
}
