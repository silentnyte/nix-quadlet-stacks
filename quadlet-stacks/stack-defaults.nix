# ==============================================================================
# STACK-DEFAULTS CONTRACT
# ------------------------------------------------------------------------------
# Input:  options.meta.* on virtualisation.quadlet.containers.<name>
# Output: Baseline containerConfig / podConfig settings:
#         - autoStart, serviceConfig.Restart, PATH injection
#         - containerConfig.volumes: /etc/localtime & /etc/timezone mounts
#         - containerConfig.environments.TZ
#         - serviceConfig.ExecStartPre: auto-creates host volume mount dirs
#         - containerConfig.networks: automatic traefik-proxy attachment
#         - meta.ip -> containerConfig.networks = [ "<traefik>:ip=<ip>" ]
#                     (parent pods automatically inherit meta.ip)
#         - meta.port -> auto-enables traefik-ext & homepage-ext
#         - meta.healthPath -> auto-enables gatus-ext
#         - meta.metricsPort -> auto-enables alloy-ext
#         - Assertions: enforces unique IP addresses across containers and pods
# See ARCHITECTURE.md for complete mapping and mechanics.
# ==============================================================================
{
  lib,
  pkgs,
  config,
  osConfig,
  ...
}:
with lib; let
  systemConfig = config;
  traefikConfig = config.hmStacks.traefik;
  hasAuthRouting =
    (systemConfig.hmStacks.authelia.enable or false)
    || ((traefikConfig.edgeIngress.enable or false) && ((traefikConfig.edgeIngress.services.authelia.mode or "blocked") != "blocked"));
  timeZone =
    if osConfig != null && osConfig ? time && osConfig.time ? timeZone
    then osConfig.time.timeZone
    else "UTC";

  # Shared helper: given a list of "host:container[:opts]" volume strings,
  # return the unique set of host-side paths that need to be created as directories.
  # Filters out read-only system mounts (/run, /etc, /nix) and named volumes.
  mkHostVolumeDirs = volumes:
    unique (filter (
        p:
          hasPrefix "/" p
          && !hasPrefix "/run" p
          && !hasPrefix "/etc" p
          && !hasPrefix "/nix" p
          && !hasInfix "/.config/sops-nix/secrets/" p
      )
      (map (v: head (splitString ":" v)) volumes));

  # Get all containers belonging to a specific pod
  getPodMemberContainers = containers: podName:
    filter (
      c:
        (c.containerConfig ? pod)
        && c.containerConfig.pod != null
        && c.containerConfig.pod != ""
        && (removeSuffix ".pod" c.containerConfig.pod == podName)
    ) (attrValues containers);

  # Extract effective IP for a pod from its member containers or direct podConfig
  getPodEffectiveIp = containers: podName: defaultIp: let
    membersWithIp = filter (c: (c.meta.ip or null) != null && c.meta.ip != "") (getPodMemberContainers containers podName);
  in
    if defaultIp != null && defaultIp != ""
    then defaultIp
    else if membersWithIp != []
    then (head membersWithIp).meta.ip
    else null;

  # Pod defaults submodule (extracted from inline definition)
  podDefaults = {
    name,
    config,
    ...
  }: let
    hostVolumeDirs = mkHostVolumeDirs (config.podConfig.volumes or []);
    stackName = name;
    hasAuth =
      (stackName != "authelia")
      && (stackName != "headscale")
      && ((config.authelia-ext.enable or false) || (systemConfig.hmStacks.${stackName}.oidc.enable or false))
      && (systemConfig.hmStacks.common.authUrl != null);
    autheliaTarget = "wait-for-auth.service";

    podIp = getPodEffectiveIp systemConfig.virtualisation.quadlet.containers stackName (config.podConfig.ip or null);
  in {
    config = mkMerge [
      {
        autoStart = mkDefault true;

        unitConfig = {
          After = ["sops-nix.service"];
        };

        serviceConfig = {
          Environment = [
            "PATH=/run/wrappers/bin:/run/current-system/sw/bin:/usr/bin:/bin"
          ];
        };

        podConfig = {
          networks = mkIf (traefikConfig.enable or false) (
            mkDefault [
              (
                if podIp != null
                then "${traefikConfig.network.name}:ip=${podIp}"
                else traefikConfig.network.name
              )
            ]
          );

          # Podman provides host.containers.internal (169.254.1.2) as a stable
          # link-local address that containers CAN use to reach host services.
          # This /etc/hosts override ensures containers can reach Traefik for
          # internal service-to-service communication (e.g., OIDC discovery).
          addHosts = mkIf (traefikConfig.enable or false) (
            mkDefault
            (optional hasAuthRouting "auth.${traefikConfig.domain}:169.254.1.2")
            # ++ (optional (systemConfig.hmStacks.pangolin.enable or false) "${traefikConfig.domain}:169.254.1.2")
          );
        };
      }

      # Auto-create host volume mount directories before the pod starts.
      # Runs on the pod's -pod.service so all member containers benefit.
      (mkIf (hostVolumeDirs != []) {
        serviceConfig.ExecStartPre = mkBefore [
          "${pkgs.coreutils}/bin/mkdir -p -m 0755 ${escapeShellArgs hostVolumeDirs}"
        ];
      })

      # Auto-configuration when traefik-ext is enabled
      (mkIf ((config.traefik-ext.enable or false) && (traefikConfig.enable or false)) {
        unitConfig.Wants = ["traefik.service"];
      })

      # Auto-configuration when authelia-ext or stack OIDC is enabled
      (mkIf hasAuth {
        unitConfig.After = [autheliaTarget];
        unitConfig.Wants = [autheliaTarget];
      })
    ];
  };

  # Container defaults submodule (extracted from inline definition)
  containerDefaults = {
    name,
    config,
    ...
  }: let
    isNotPOD = !(config.containerConfig ? pod) || config.containerConfig.pod == null || config.containerConfig.pod == "";
    stackName =
      if isNotPOD
      then name
      else removeSuffix ".pod" config.containerConfig.pod;
    podServiceName = "${stackName}-pod.service";
    hostVolumeDirs = mkHostVolumeDirs (config.containerConfig.volumes or []);
    hasAuth =
      (stackName != "authelia")
      && (stackName != "headscale")
      && ((config.authelia-ext.enable or false) || (systemConfig.hmStacks.${stackName}.oidc.enable or false))
      && (systemConfig.hmStacks.common.authUrl != null);
    autheliaTarget = "wait-for-auth.service";
  in {
    options.meta = {
      # 1. Identity & Presentation
      displayName = mkOption {
        type = types.str;
        default = name;
        description = "Display name for dashboards (Homepage, Glance) and alerts (Gatus).";
      };

      group = mkOption {
        type = types.str;
        default = "Services";
        description = "Category/group for dashboards and monitors.";
      };

      description = mkOption {
        type = types.str;
        default = "";
        description = "Short description of the service.";
      };

      icon = mkOption {
        type = types.str;
        default = stackName;
        description = "Icon identifier (e.g. 'vaultwarden', 'immich').";
      };

      parent = mkOption {
        type = types.nullOr types.str;
        default = null;
        description = "Parent stack or service name for grouping auxiliary containers (e.g. database, redis).";
      };

      # 2. Networking & Routing
      port = mkOption {
        type = types.str;
        default = "";
        description = ''
          Primary listening port of the service inside the container.
          Setting this automatically:
          - Enables traefik-ext (routes HTTPS traffic to this container port).
          - Enables homepage-ext (creates a dashboard entry).
          - Sets traefik-ext.port = meta.port.
        '';
      };

      subdomain = mkOption {
        type = types.str;
        default = stackName;
        description = "Ingress subdomain for reverse proxy.";
      };

      expose = mkOption {
        type = types.bool;
        default = false;
        description = "Whether service is public internet (true) or private LAN/VPN only (false).";
      };

      edge = {
        enable = mkOption {
          type = types.bool;
          default = config.meta.port != "";
          description = "Whether this service should be discoverable for edge ingress routing.";
        };

        mode = mkOption {
          type = types.enum ["public" "private" "blocked"];
          default =
            if config.meta.expose
            then "public"
            else "private";
          description = "Target access control mode on the edge proxy.";
        };
      };

      ip = mkOption {
        type = types.nullOr types.str;
        default = null;
        description = ''
          Static IP address for the container on the Traefik proxy network.
          Setting this automatically:
          - Standalone containers: Injects `containerConfig.networks = [ "<traefik>:ip=<ip>" ]`.
          - Pod containers: The parent pod automatically inherits this IP (`podConfig.networks`).
          - Validated by global uniqueness assertion across all containers and pods.
        '';
      };

      # 3. Observability & Health
      healthPath = mkOption {
        type = types.str;
        default = "";
        example = "/api/health";
        description = ''
          Healthcheck HTTP endpoint path.
          When non-empty, automatically enables gatus-ext with baseUrl = meta.internalUrl
          and default conditions (200 OK).
        '';
      };

      healthConditions = mkOption {
        type = types.listOf types.str;
        default = ["[STATUS] == 200"];
        description = "List of Gatus condition expressions for health checks.";
      };

      metricsPort = mkOption {
        type = types.str;
        default = "";
        description = ''
          Prometheus metrics scrape port.
          When non-empty, automatically enables alloy-ext to scrape
          `<internalHost>:<metricsPort><metricsPath>`.
        '';
      };

      metricsPath = mkOption {
        type = types.str;
        default = "/metrics";
        example = "/metrics";
        description = "Prometheus metrics scrape path.";
      };

      logging = mkOption {
        type = types.bool;
        default = true;
        description = "Enable centralized log scraping with Alloy/Loki for this container.";
      };

      socketProxy = mkOption {
        type = types.bool;
        default = false;
        description = ''
          Whether this container requires access to the Docker/Podman socket.
          When true, automatically enables `socket-proxy-ext`. If the `socket-proxy` stack
          is enabled, the container connects over the `socket-proxy` network via TCP.
          If disabled, the host Podman socket is mounted directly into the container.
        '';
      };

      # 4. Computed Canonical Addresses
      internalHost = mkOption {
        type = types.str;
        default =
          if (!isNotPOD)
          then stackName
          else name;
        description = "Host address for intra-pod or container-to-container calls. Automatically handles pods.";
      };

      internalUrl = mkOption {
        type = types.str;
        readOnly = true;
        default = let
          resolvedPort =
            if config.meta.port != ""
            then config.meta.port
            else (config.traefik-ext.port or "");
        in
          if resolvedPort != ""
          then "http://${config.meta.internalHost}:${resolvedPort}"
          else "http://${config.meta.internalHost}";
        description = "Base internal HTTP URL.";
      };

      externalHost = mkOption {
        type = types.str;
        readOnly = true;
        default =
          if (traefikConfig.enable or false)
          then
            (
              if config.meta.subdomain == ""
              then traefikConfig.domain
              else "${config.meta.subdomain}.${traefikConfig.domain}"
            )
          else config.meta.internalHost;
        description = "Public or reverse-proxied host for users (without protocol).";
      };

      externalUrl = mkOption {
        type = types.str;
        readOnly = true;
        default =
          if (traefikConfig.enable or false)
          then "https://${config.meta.externalHost}"
          else config.meta.internalUrl;
        description = "Public or reverse-proxied URL for users.";
      };
    };

    options.backupDatabases = mkOption {
      type = types.listOf (types.submodule {
        options = {
          type = mkOption {
            type = types.enum ["postgresql" "sqlite" "mysql" "mariadb" "custom"];
            description = "Engine type of the database.";
          };
          name = mkOption {
            type = types.str;
            default = name;
            description = "Name of the database or app target.";
          };
          user = mkOption {
            type = types.nullOr types.str;
            default = null;
            description = "Database user for postgres/mysql dumps.";
          };
          path = mkOption {
            type = types.nullOr types.str;
            default = null;
            description = "Path to database file inside container (for SQLite).";
          };
          customCommand = mkOption {
            type = types.nullOr types.str;
            default = null;
            description = "Custom dump command to execute inside container if type is custom.";
          };
        };
      });
      default = [];
      description = "List of databases associated with this container to be backed up before snapshots run. Set to [] to disable.";
    };

    config = mkMerge [
      {
        alloy-ext.loggingEnable = mkDefault (config.meta.logging && (systemConfig.hmStacks.alloy.enable or false));

        autoStart = mkDefault isNotPOD;

        unitConfig = {
          After = ["sops-nix.service"];
        };

        # Service settings: inject PATH with wrappers for rootless podman newuidmap support.
        # Restart settings apply to standalone containers only (pod service manages pod restarts).
        serviceConfig =
          {
            Environment = [
              "PATH=/run/wrappers/bin:/run/current-system/sw/bin:/usr/bin:/bin"
            ];
          }
          // optionalAttrs isNotPOD {
            Restart = mkDefault "on-failure"; # always on-failure on-abnormal
            StartLimitBurst = mkDefault 5;
            StartLimitInterval = mkDefault "180s";
            RestartSec = mkDefault "5s";
          };

        containerConfig = {
          autoUpdate = mkDefault "registry";
          networks = mkIf ((traefikConfig.enable or false) && isNotPOD) (
            mkBefore [
              (
                if config.meta.ip != null
                then "${traefikConfig.network.name}:ip=${config.meta.ip}"
                else traefikConfig.network.name
              )
            ]
          );
          addHosts = mkIf ((traefikConfig.enable or false) && isNotPOD) (
            mkBefore
            (optional hasAuthRouting "auth.${traefikConfig.domain}:169.254.1.2")
            # ++ (optional (systemConfig.hmStacks.pangolin.enable or false) "${traefikConfig.domain}:169.254.1.2")
          );
          volumes = mkBefore [
            "${pkgs.tzdata}/share/zoneinfo/${timeZone}:/etc/localtime:ro"
            "${pkgs.writeText "timezone" timeZone}:/etc/timezone:ro"
          ];
          environments = {
            TZ = mkDefault (replaceStrings ["Etc/"] [""] timeZone);
          };
        };
      }

      # Auto-create host volume mount directories before the container starts.
      # Applies to ALL containers (standalone and pod members) via serviceConfig drop-in.
      # Uses mkBefore so any stack-level ExecStartPre entries run after the mkdir.
      (mkIf (hostVolumeDirs != []) {
        serviceConfig.ExecStartPre = mkBefore [
          "${pkgs.coreutils}/bin/mkdir -p -m 0755 ${escapeShellArgs hostVolumeDirs}"
        ];
      })

      # Auto-configuration when traefik-ext is enabled
      (mkIf (
          (config.traefik-ext.enable or false)
          && (traefikConfig.enable or false)
          && !(name == "crowdsec" && !(systemConfig.hmStacks.crowdsec.remoteAgent.enable or false))
        ) {
          unitConfig.Wants = ["traefik.service"];
        })

      # Auto-configuration when authelia-ext or stack OIDC is enabled
      (mkIf hasAuth {
        unitConfig.After = [autheliaTarget];
        unitConfig.Wants = [autheliaTarget];
      })

      # Auto-configuration when container is in a pod
      (mkIf (!isNotPOD) {
        # BindsTo and After are added automatically by quadlet generator
        # Requires = mkDefault podServiceName;
        unitConfig.PartOf = mkDefault podServiceName;
      })

      # Convention over configuration: auto-wire extensions from meta at priority 1500
      # This allows stack modules to use mkDefault (priority 1000) and users to use direct assignments (priority 100).
      (mkIf (config.meta.port != "") {
        traefik-ext = {
          enable = mkOptionDefault true;
          port = mkOptionDefault config.meta.port;
          subdomain = mkOptionDefault config.meta.subdomain;
          expose = mkOptionDefault config.meta.expose;
        };

        homepage-ext = {
          enable = mkOptionDefault true;
          displayName = mkOptionDefault config.meta.displayName;
          group = mkOptionDefault config.meta.group;
          description = mkOptionDefault config.meta.description;
          icon = mkOptionDefault config.meta.icon;
          href = mkOptionDefault config.meta.externalUrl;
        };
      })

      (mkIf (config.meta.healthPath != "") {
        gatus-ext = {
          enable = mkOptionDefault true;
          displayName = mkOptionDefault config.meta.displayName;
          group = mkOptionDefault config.meta.group;
          endpoint = mkOptionDefault config.meta.healthPath;
          baseUrl = mkOptionDefault config.meta.internalUrl;
          conditions = mkOptionDefault config.meta.healthConditions;
        };
      })

      (mkIf (config.meta.metricsPort != "") {
        alloy-ext = {
          metricsPort = mkOptionDefault config.meta.metricsPort;
          metricsPath = mkOptionDefault config.meta.metricsPath;
        };
      })

      # Health check defaults: when healthCmd is configured,
      # apply recommended global baseline timing, kill policy, and systemd readiness notification.
      (mkIf (config.containerConfig.healthCmd != null && config.containerConfig.healthCmd != "") {
        containerConfig = {
          healthStartPeriod = mkDefault "90s";
          healthInterval = mkDefault "20s";
          healthTimeout = mkDefault "10s";
          healthRetries = mkDefault 3;
          healthOnFailure = mkDefault "kill";
          notify = mkDefault "healthy";
        };
      })
    ];
  };
in {
  # Clean, grouped option declaration
  options.virtualisation.quadlet = {
    pods = mkOption {
      type = types.attrsOf (types.submodule podDefaults);
    };
    containers = mkOption {
      type = types.attrsOf (types.submodule containerDefaults);
    };
  };

  config = {
    assertions = let
      # Find pods where more than one member container defines meta.ip
      podsWithMultipleContainerIps = filter (
        podName: let
          membersWithIp = filter (c: (c.meta.ip or null) != null && c.meta.ip != "") (getPodMemberContainers config.virtualisation.quadlet.containers podName);
        in
          length membersWithIp > 1
      ) (attrNames config.virtualisation.quadlet.pods);

      # Get a list of all defined IPs across standalone containers (not in a pod)
      standaloneContainers =
        filterAttrs (
          _: c:
            !(c.containerConfig ? pod) || c.containerConfig.pod == null || c.containerConfig.pod == ""
        )
        config.virtualisation.quadlet.containers;

      containersWithIPs =
        filterAttrs (
          _: v:
            (v.meta.ip or null) != null || (v.containerConfig ? ip && v.containerConfig.ip != null && v.containerConfig.ip != "")
        )
        standaloneContainers;

      containerIps =
        mapAttrsToList (
          _: v:
            if (v.meta.ip or null) != null
            then v.meta.ip
            else v.containerConfig.ip
        )
        containersWithIPs;

      # Get effective IPs across pods (either via podConfig.ip or inherited from a member container's meta.ip)
      podsWithIps =
        mapAttrsToList (
          podName: pod:
            getPodEffectiveIp config.virtualisation.quadlet.containers podName (pod.podConfig.ip or null)
        )
        config.virtualisation.quadlet.pods;

      validPodIps = filter (ip: ip != null && ip != "") podsWithIps;

      allIps = containerIps ++ validPodIps;
      uniqueIps = unique allIps;
      duplicates = filter (ip: (builtins.length (filter (i: i == ip) allIps)) > 1) uniqueIps;
    in [
      {
        assertion = podsWithMultipleContainerIps == [];
        message = "Multiple containers in the same pod are attempting to set meta.ip for pod(s): ${concatStringsSep ", " podsWithMultipleContainerIps}. A pod can only have one static IP.";
      }
      {
        assertion = builtins.length allIps == builtins.length uniqueIps;
        message = "Duplicate IP addresses found across virtualisation.quadlet containers and pods: ${concatStringsSep ", " duplicates}. Please ensure each container/pod has a unique IP address.";
      }
    ];
  };
}
