# ==============================================================================
# AUTHELIA-EXT CONTRACT
# ------------------------------------------------------------------------------
# Input:  virtualisation.quadlet.containers.<name>.authelia-ext = {
#           enable = true;
#           rulesOrder = 1000;
#           rules = [ { policy = "one_factor"; ... } ];
#         }
# Output: - Registers Traefik `authelia` and `authelia-basic` ForwardAuth middlewares
#           (local internalUrl when Authelia runs on this host, or common.authUrl remotely)
#         - Injects Authelia forwardAuth into Traefik routing middleware:
#           traefik-ext.extraMiddleware = [ "authelia" ]
#         - Exports local rule entries via hmStacks.authelia.accessControl.exportedRuleEntries
#           for cross-host aggregation and merges local + extraRuleEntries into
#           hmStacks.authelia.settings.access_control.rules ahead of the wildcard fallback.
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
  authUrl = config.hmStacks.common.authUrl or null;
  hasAuth = autheliaEnable || (authUrl != null);
  normalizedAuthUrl = removeSuffix "/" authUrl;

  edgeIngressCfg = traefikCfg.edgeIngress or {};
  authEdgeSvc = edgeIngressCfg.services.authelia or null;
  usesEdgeAuthelia =
    (!autheliaEnable)
    && (edgeIngressCfg.enable or false)
    && (authEdgeSvc != null)
    && (authEdgeSvc.mode != "blocked")
    && (hasAttr authEdgeSvc.node (edgeIngressCfg.nodeAddresses or {}));
  usesEdgeMtls = usesEdgeAuthelia && (edgeIngressCfg.mtls.enable or false);
  authEdgeHost = "${authEdgeSvc.subdomain}.${traefikCfg.domain}";
  authEdgeIP = edgeIngressCfg.nodeAddresses.${authEdgeSvc.node};
  authEdgePort =
    if authEdgeSvc.port != null
    then authEdgeSvc.port
    else if usesEdgeMtls
    then 8443
    else 443;
  authEdgeTls = optionalAttrs usesEdgeMtls {
    tls = {
      cert = "/run/secrets/edge_mtls_cert";
      key = "/run/secrets/edge_mtls_key";
    };
  };

  autheliaMainCfg = config.virtualisation.quadlet.containers.authelia-main;
  forwardAuthBaseUrl =
    if autheliaEnable
    then autheliaMainCfg.meta.internalUrl
    else if usesEdgeAuthelia
    then "${authEdgeSvc.scheme}://${authEdgeHost}:${toString authEdgePort}"
    else normalizedAuthUrl;
  forwardAuthExternalUrl =
    if autheliaEnable
    then autheliaMainCfg.meta.externalUrl
    else normalizedAuthUrl;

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

    config = mkIf (hasAuth && cfg.enable) {
      traefik-ext.extraMiddleware = ["authelia"];
    };
  };

  ruleContainers =
    config.virtualisation.quadlet.containers
    |> attrValues
    |> filter (c: (c.authelia-ext.enable or false) && c.authelia-ext.rules != []);

  localRuleEntries =
    map (c: {
      inherit (c.authelia-ext) rulesOrder;
      rules = map cleanRule c.authelia-ext.rules;
    })
    ruleContainers;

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
    (localRuleEntries ++ config.hmStacks.authelia.accessControl.extraRuleEntries ++ [fallbackRuleEntry])
    |> sortOn (e: e.rulesOrder)
    |> concatMap (e: e.rules);
in {
  options.virtualisation.quadlet.containers = mkOption {
    type = types.attrsOf (types.submodule autheliaContainerOptions);
  };

  options.hmStacks.authelia.accessControl = {
    extraRuleEntries = mkOption {
      type = types.listOf (types.submodule {
        options = {
          rulesOrder = mkOption {
            type = types.int;
            default = 1000;
            description = "Ordering priority for this rule group in Authelia's `access_control.rules`.";
          };
          rules = mkOption {
            type = types.listOf types.attrs;
            default = [];
            description = "Cleaned Authelia `access_control.rules` entries in this group.";
          };
        };
      });
      default = [];
      description = "Additional ordered Authelia `access_control` rule entries (e.g., aggregated from remote hosts) merged ahead of the wildcard fallback.";
    };

    exportedRuleEntries = mkOption {
      type = types.listOf types.attrs;
      readOnly = true;
      visible = false;
      default = localRuleEntries;
      description = "Cleaned per-container Authelia `access_control` rule entries exported for cross-host aggregation.";
    };
  };

  # Register Traefik ForwardAuth middlewares locally or against remote common.authUrl;
  # assemble access_control.rules on the host running Authelia (mkDefault lets path overrides win).
  config = mkMerge [
    (mkIf (hasAuth && (traefikCfg.enable or false)) {
      hmStacks.traefik.dynamicConfig = mkDefault {
        http.middlewares = {
          # default forwardAuth middleware
          authelia.forwardAuth =
            {
              # URL-encode authelia_url query parameter per Authelia forward-auth spec
              address = "${forwardAuthBaseUrl}/api/authz/forward-auth?authelia_url=${escapeURL "${forwardAuthExternalUrl}/"}";
              trustForwardHeader = true;
              authResponseHeaders = [
                "Remote-User"
                "Remote-Groups"
                "Remote-Email"
                "Remote-Name"
              ];
              # FIXME(authelia): authelia.forwardAuth.max setting breaks traefik
              # maxBodySize = mkDefault 10485760;
              maxResponseBodySize = mkDefault 8192;
            }
            // authEdgeTls;

          # forwardAuth middleware for headless clients like Subsonic
          authelia-basic.forwardAuth =
            {
              address = "${forwardAuthBaseUrl}/api/authz/forward-auth?auth=basic";
              trustForwardHeader = true;
              authResponseHeaders = ["Remote-User"];
              maxResponseBodySize = mkDefault 8192;
            }
            // authEdgeTls;
        };
      };
    })

    # Point Traefik directly at the edge Authelia node so ForwardAuth does not loop through
    # local :443 (which lacks trustedProxies and strips X-Forwarded-* headers).
    (mkIf usesEdgeAuthelia {
      virtualisation.quadlet.containers.traefik.containerConfig.addHosts = [
        "${authEdgeHost}:${authEdgeIP}"
      ];
    })

    (mkIf autheliaEnable {
      hmStacks.authelia.settings = mkDefault {
        access_control.rules = orderedRules;
      };
    })
  ];
}
