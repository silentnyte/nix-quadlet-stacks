# ==============================================================================
# TRAEFIK-EXT CONTRACT
# ------------------------------------------------------------------------------
# Input:  virtualisation.quadlet.containers.<name>.traefik-ext
#         - meta.port         -> triggers traefik-ext.enable (when != "") and sets port
#         - meta.subdomain    -> sets traefik-ext.subdomain
#         - meta.expose       -> sets traefik-ext.expose (public vs private middleware chain)
#         - meta.internalHost -> sets traefik-ext.internalHost (resolves pod hostname)
# Output: Injects Traefik labels into `containerConfig.labels`:
#         - traefik.enable = "true"
#         - traefik.http.routers.<name>.rule = Host(...)
#         - traefik.http.services.<name>.loadbalancer.server.port = <port>
#         - traefik.http.routers.<name>.middlewares = <extraMiddleware> + <public|private-chain>
#         - traefik.http.routers.<name>.entrypoints = "websecure,websecure-internal"
#         - Optional: dynamicConfigExport for remote file providers
# See ARCHITECTURE.md for complete mapping and mechanics.
# ==============================================================================
{
  lib,
  config,
  ...
}:
with lib; let
  # Reference to Traefik stack configuration
  traefikCfg = config.hmStacks.traefik or {enable = false;};
  traefikEnable = traefikCfg.enable or (traefikCfg.remoteExport.enable or false);

  # Submodule configuration for Traefik extension
  traefikContainerOptions = {
    name,
    config,
    ...
  }: let
    cfg = config.traefik-ext;
  in {
    options.traefik-ext = {
      enable = mkOption {
        type = types.bool;
        default = config.meta.port != "";
        description = ''
          Enable Traefik integration for this container.
          When enabled, automatically generates Traefik labels and adds container to Traefik network.
        '';
      };

      serviceName = mkOption {
        type = types.str;
        default = name;
        description = ''
          Service name used in Traefik router and service definitions.
          Defaults to the container name.
        '';
      };

      internalHost = mkOption {
        type = types.str;
        default = config.meta.internalHost;
        description = ''
          Hostname used for internal container-to-container communication.
          Defaults to meta.internalHost (which automatically resolves pod hostnames).
        '';
      };

      subdomain = mkOption {
        type = types.str;
        default = config.meta.subdomain;
        description = ''
          Subdomain for the service (e.g., 'app' results in app.example.com).
          Defaults to meta.subdomain. Set to empty string for apex domain.
        '';
      };

      port = mkOption {
        type = types.str;
        default = config.meta.port;
        description = ''
          Container port that Traefik forwards traffic to.
          This is the port your application listens on inside the container.
          Defaults to meta.port.
        '';
      };

      expose = mkOption {
        type = types.bool;
        default = config.meta.expose;
        description = ''
          Public access control:
          - false: Apply 'private' middleware (internal networks only)
          - true: Apply 'public' middleware (internet accessible with rate limiting, security headers)
          Defaults to meta.expose.
        '';
      };

      extraMiddleware = mkOption {
        type = types.listOf types.str;
        default = [];
        description = ''
          Additional middleware to apply to this service.
          Middleware are applied in order: extraMiddleware first, then public/private.

          Example: [ "authelia" "custom-headers" ]
        '';
        example = [
          "authelia"
          "geoblock"
        ];
      };

      useBaseMiddleware = mkOption {
        type = types.bool;
        default = true;
        description = ''
          Whether to append the default public-chain or private-chain middleware.
          Set to false if you want full manual control over the middleware chain.
        '';
      };

      certResolver = mkOption {
        type = types.nullOr types.str;
        default = null;
        description = ''
          Certificate resolver to use for TLS.
          Leave null to use the entrypoint's default certificate (e.g., wildcard).
          Set this only if you need a specific certificate for this router.
        '';
      };

      entryPoints = mkOption {
        type = types.listOf types.str;
        default = [
          "websecure"
          "websecure-internal"
        ];
        description = ''
          Entry points for the router.
          Defaults to ["websecure" "websecure-internal"] (HTTPS).
        '';
      };

      rule = mkOption {
        type = types.str;
        default = ''Host(`${cfg.host}`)'';
        description = ''
          Full Traefik routing rule for this service.
          Defaults to Host(`<subdomain>.<domain>`).
          Override to add extra conditions, e.g.:
          "Host(`app.example.com`) && !PathPrefix(`/api/v1`)"
        '';
      };

      # Computed read-only values
      host = mkOption {
        type = types.str;
        readOnly = true;
        description = ''
          Computed full hostname for the service (e.g., app.example.com).
          Use this in environment variables or other configuration.
        '';
        default =
          if traefikEnable
          then let
            fullHost =
              if (cfg.subdomain == "")
              then traefikCfg.domain
              else "${cfg.subdomain}.${traefikCfg.domain}";
          in
            fullHost
          else name; # Fallback to container name if Traefik is disabled
      };

      url = mkOption {
        type = types.str;
        readOnly = true;
        description = ''
          Computed full HTTPS URL for the service (e.g., https://app.example.com).
          Use this in environment variables or other configuration.
        '';
        default =
          if traefikEnable
          then "https://${cfg.host}"
          else "";
      };

      internalUrl = mkOption {
        type = types.str;
        readOnly = true;
        description = ''
          Computed internal container-to-container URL (e.g., http://myapp:8080).
          Use this when other containers need to reach this service directly,
          without going through Traefik. Always set, regardless of whether
          Traefik is enabled.
        '';
        default =
          if cfg.port == ""
          then "http://${cfg.internalHost}"
          else "http://${cfg.internalHost}:${cfg.port}";
      };

      dynamicConfigExport = mkOption {
        type = types.attrs;
        default = {};
        description = "Exported dynamic config (routers/services) for this container for remote hubs.";
      };
    };

    config = let
      enableTraefik = traefikEnable && cfg.enable;

      # Build middleware chain: [extra...] → [public-chain|private-chain]
      baseMiddleware =
        if cfg.expose
        then "public-chain"
        else "private-chain";
      allMiddleware = cfg.extraMiddleware ++ (optional cfg.useBaseMiddleware baseMiddleware);
      middlewareString = builtins.concatStringsSep "," (map (m:
        if strings.hasInfix "@" m
        then m
        else "${m}@file")
      allMiddleware);
      entryPointsString = builtins.concatStringsSep "," cfg.entryPoints;

      effectiveRule =
        if (traefikCfg.proxyValidation.enable or false) && (traefikCfg.proxyValidation.secret or null != null)
        then "${cfg.rule} && (Header(`${traefikCfg.proxyValidation.headerName}`, `${traefikCfg.proxyValidation.secret}`) || ClientIP(${concatMapStringsSep ", " (c: "`${c}`") traefikCfg.internalAllowedRanges}))"
        else cfg.rule;
    in
      mkIf enableTraefik {
        # Automatically generate Traefik labels
        containerConfig.labels =
          {
            "traefik.enable" = "true";

            # Router configuration
            "traefik.http.routers.${cfg.serviceName}.rule" = effectiveRule;
            "traefik.http.routers.${cfg.serviceName}.service" = cfg.serviceName;
            "traefik.http.routers.${cfg.serviceName}.middlewares" = middlewareString;
            "traefik.http.routers.${cfg.serviceName}.entrypoints" = entryPointsString;
            "traefik.http.routers.${cfg.serviceName}.tls" = "true";
          }
          // optionalAttrs (cfg.port != "") {
            # Service configuration (loadbalancer port)
            "traefik.http.services.${cfg.serviceName}.loadbalancer.server.port" = cfg.port;
          }
          // optionalAttrs (cfg.certResolver != null) {
            "traefik.http.routers.${cfg.serviceName}.tls.certresolver" = cfg.certResolver;
          };

        # Export dynamic configuration suitable for File Provider in a remote hub
        traefik-ext.dynamicConfigExport = {
          http =
            {
              routers."${cfg.serviceName}" = {
                rule = effectiveRule;
                service = cfg.serviceName;
                middlewares = allMiddleware;
                inherit (cfg) entryPoints;
                tls =
                  if cfg.certResolver != null
                  then {inherit (cfg) certResolver;}
                  else {};
              };
            }
            // optionalAttrs (cfg.port != "") {
              services."${cfg.serviceName}" = {
                loadBalancer = {
                  servers = [
                    {url = "http://${cfg.internalHost}:${cfg.port}";}
                  ];
                };
              };
            };
        };
      };
  };
in {
  options.virtualisation.quadlet.containers = mkOption {
    type = types.attrsOf (types.submodule traefikContainerOptions);
  };

  # Validation: ensure referenced middleware exists in dynamic config
  config = let
    # Get list of valid middleware from Traefik dynamic config.
    # traefik/default.nix exposes `dynamicConfig` as a raw attrset (no apply transform)
    # specifically so this validation can inspect the middleware names at build time.
    validMiddlewares =
      if
        (traefikCfg.enable or false)
        && traefikCfg ? dynamicConfig
        && traefikCfg.dynamicConfig ? http
        && traefikCfg.dynamicConfig.http ? middlewares
      then attrNames traefikCfg.dynamicConfig.http.middlewares
      else [];

    # Find all containers using traefik-ext with custom middleware
    containersWithMiddleware =
      config.virtualisation.quadlet.containers
      |> attrValues
      |> filter (c: (c.traefik-ext.enable or false) && c.traefik-ext.extraMiddleware != []);

    invalidMiddleware = let
      checkContainer = c:
        c.traefik-ext.extraMiddleware
        |> filter (m: !(builtins.elem m validMiddlewares));
      results = map checkContainer containersWithMiddleware;
      flat = builtins.concatLists results;
    in
      if flat == []
      then null
      else builtins.head flat;
  in
    mkIf traefikEnable {
      assertions = [
        {
          assertion = invalidMiddleware == null;
          message = ''
            Traefik middleware "${invalidMiddleware}" is not registered in the dynamic configuration.

            Valid middleware: ${builtins.concatStringsSep ", " validMiddlewares}

            Check your traefik-ext.extraMiddleware configuration.
          '';
        }
      ];
    };
}
