# ==============================================================================
# AUTHELIA-EXT CONTRACT
# ------------------------------------------------------------------------------
# Input:  virtualisation.quadlet.containers.<name>.authelia-ext = {
#           enable = true;
#           rulesOrder = 1000;
#           rules = [ { policy = "one_factor"; ... } ];
#         }
# Output: - Injects Authelia forwardAuth into Traefik routing middleware:
#           traefik-ext.extraMiddleware = [ "authelia" ]
#         - Aggregates enabled container access_control.rules (sorted by
#           rulesOrder) into hmStacks.authelia.settings.access_control.rules
#           ahead of the trailing wildcard fallback rule.
# See ARCHITECTURE.md for complete mapping and mechanics.
# ==============================================================================
{
  lib,
  config,
  ...
}:
with lib; let
  autheliaEnable = config.hmStacks.authelia.enable or false;
  traefikCfg = config.hmStacks.traefik;

  # Strip null/empty optional rule fields so Authelia YAML receives clean entries
  cleanRule = rule: filterAttrs (n: v: n != "_module" && v != null && v != [] && v != "") rule;

  # Authelia extension submodule for individual Quadlet containers
  autheliaContainerOptions = {config, ...}: let
    containerCfg = config;
    cfg = config.authelia-ext;
  in {
    options.authelia-ext = {
      enable = mkOption {
        type = types.bool;
        default = false;
        description = ''
          Enable Authelia ForwardAuth protection for this container.
          When true, automatically appends "authelia" to traefik-ext.extraMiddleware
          and merges any configured access_control rules into Authelia settings.
        '';
      };

      rulesOrder = mkOption {
        type = types.int;
        default = 1000;
        description = ''
          Ordering priority for this container's rules in Authelia's `access_control.rules`.
          Lower numbers appear earlier (higher precedence); values below 9999 precede the wildcard fallback rule.

          See <https://www.authelia.com/configuration/security/access-control/#rule-matching-concept-1-sequential-order>
        '';
      };

      rules = mkOption {
        type = types.listOf (types.submodule ({config, ...}: let
          ruleCfg = config;
        in {
          options = {
            domain = mkOption {
              type = types.listOf types.str;
              default =
                if ruleCfg.domain_regex == []
                then [containerCfg.traefik-ext.host]
                else [];
              defaultText = literalExpression "[ config.traefik-ext.host ]";
              description = ''
                Domain(s) matched by this rule. Defaults to the container's Traefik host unless `domain_regex` is set.

                See <https://www.authelia.com/configuration/security/access-control/#domain>
              '';
            };

            domain_regex = mkOption {
              type = types.listOf types.str;
              default = [];
              description = ''
                Regular expression(s) matching the domain for this rule.

                See <https://www.authelia.com/configuration/security/access-control/#domain_regex>
              '';
            };

            policy = mkOption {
              type = types.enum ["deny" "bypass" "one_factor" "two_factor"];
              description = ''
                Authorization policy to apply when all rule criteria match.

                See <https://www.authelia.com/configuration/security/access-control/#policy>
              '';
            };

            subject = mkOption {
              type = types.listOf (types.either types.str (types.listOf types.str));
              default = [];
              description = ''
                User or group subject criteria for this rule.

                See <https://www.authelia.com/configuration/security/access-control/#subject>
              '';
            };

            methods = mkOption {
              type = types.listOf types.str;
              default = [];
              description = ''
                HTTP request method criteria for this rule.

                See <https://www.authelia.com/configuration/security/access-control/#methods>
              '';
            };

            networks = mkOption {
              type = types.listOf types.str;
              default = [];
              description = ''
                Source network names or CIDR ranges matched by this rule.

                See <https://www.authelia.com/configuration/security/access-control/#networks>
              '';
            };

            resources = mkOption {
              type = types.listOf types.str;
              default = [];
              description = ''
                Path and query regex criteria matched by this rule.

                See <https://www.authelia.com/configuration/security/access-control/#resources>
              '';
            };
          };
        }));
        default = [];
        description = ''
          Per-container Authelia `access_control.rules` entries merged into `hmStacks.authelia.settings`.

          See <https://www.authelia.com/configuration/security/access-control/#rules>
        '';
      };
    };

    config = mkIf (autheliaEnable && cfg.enable) {
      traefik-ext.extraMiddleware = ["authelia"];
    };
  };

  ruleContainers =
    config.virtualisation.quadlet.containers
    |> attrValues
    |> filter (c: (c.authelia-ext.enable or false) && c.authelia-ext.rules != []);

  # Keep wildcard catch-all behind default (1000) per-app rules while allowing explicit >= 9999 rules after it
  fallbackRuleEntry = {
    rulesOrder = 9999;
    rules = [
      {
        domain = "*.${traefikCfg.domain}";
        policy = "two_factor";
      }
    ];
  };

  orderedRules =
    (map (c: {inherit (c.authelia-ext) rulesOrder rules;}) ruleContainers ++ [fallbackRuleEntry])
    |> sortOn (e: e.rulesOrder)
    |> concatMap (e: map cleanRule e.rules);
in {
  options.virtualisation.quadlet.containers = mkOption {
    type = types.attrsOf (types.submodule autheliaContainerOptions);
  };

  # Use mkDefault to match authelia/default.nix settings priority so path overrides still win cleanly
  config = mkIf autheliaEnable {
    hmStacks.authelia.settings = mkDefault {
      access_control.rules = orderedRules;
    };
  };
}
