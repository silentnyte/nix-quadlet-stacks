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
    || ((traefikConfig.edgeIngress.enable or false) && ((traefikConfig.edgeIngress.services.authelia.mode or "blocked") != "blocked"))
    || ((systemConfig.hmStacks.common.authUrl or null) != null);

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
          networks = mkIf (traefikConfig.enable or false) (mkDefault [traefikConfig.network.name]);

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
          "${pkgs.coreutils}/bin/mkdir -p ${escapeShellArgs hostVolumeDirs}"
        ];
      })

      # Auto-configuration when traefik-ext is enabled
      (mkIf ((config.traefik-ext.enable or false) && (traefikConfig.enable or false)) {
        unitConfig.Wants = ["traefik.service"];
      })

      # Auto-configuration when authelia-ext or stack OIDC is enabled
      (mkIf hasAuth {
        unitConfig.After = [autheliaTarget];
        unitConfig.Requires = [autheliaTarget];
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
    podServiceName = "${removeSuffix ".pod" config.containerConfig.pod}-pod.service";
    hostVolumeDirs = mkHostVolumeDirs (config.containerConfig.volumes or []);
    stackName = head (splitString "-" name);
    hasAuth =
      (stackName != "authelia")
      && (stackName != "headscale")
      && ((config.authelia-ext.enable or false) || (systemConfig.hmStacks.${stackName}.oidc.enable or false))
      && (systemConfig.hmStacks.common.authUrl != null);
    autheliaTarget = "wait-for-auth.service";
  in {
    options.stackMetadata = {
      displayName = mkOption {
        type = types.str;
        default = name;
        description = "Display name for the stack (used by homepage, etc.)";
      };
      group = mkOption {
        type = types.str;
        default = "Services";
        description = "Category group (used by homepage, gatus, etc.)";
      };
      description = mkOption {
        type = types.str;
        default = "";
        description = "Short description of the service";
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
        alloy-ext.loggingEnable = mkDefault (systemConfig.hmStacks.alloy.enable or false);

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
          networks = mkIf ((traefikConfig.enable or false) && isNotPOD) (mkBefore [traefikConfig.network.name]);
          addHosts = mkIf ((traefikConfig.enable or false) && isNotPOD) (
            mkBefore
            (optional hasAuthRouting "auth.${traefikConfig.domain}:169.254.1.2")
            # ++ (optional (systemConfig.hmStacks.pangolin.enable or false) "${traefikConfig.domain}:169.254.1.2")
          );
          volumes = mkBefore [
            "${pkgs.tzdata}/share/zoneinfo/${osConfig.time.timeZone}:/etc/localtime:ro"
            "${pkgs.writeText "timezone" osConfig.time.timeZone}:/etc/timezone:ro"
          ];
          environments = {
            TZ = mkDefault (replaceStrings ["Etc/"] [""] osConfig.time.timeZone);
          };
        };
      }

      # Auto-create host volume mount directories before the container starts.
      # Applies to ALL containers (standalone and pod members) via serviceConfig drop-in.
      # Uses mkBefore so any stack-level ExecStartPre entries run after the mkdir.
      (mkIf (hostVolumeDirs != []) {
        serviceConfig.ExecStartPre = mkBefore [
          "${pkgs.coreutils}/bin/mkdir -p ${escapeShellArgs hostVolumeDirs}"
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
        unitConfig.Requires = [autheliaTarget];
      })

      # Auto-configuration when container is in a pod
      (mkIf (!isNotPOD) {
        # BindsTo and After are added automatically by quadlet generator
        # Requires = mkDefault podServiceName;
        unitConfig.PartOf = mkDefault podServiceName;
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
      # Get a list of all defined IPs across containers
      containersWithIPs = lib.filterAttrs (_: v: v.containerConfig ? ip && v.containerConfig.ip != null && v.containerConfig.ip != "") config.virtualisation.quadlet.containers;
      containerIps = lib.mapAttrsToList (_: v: v.containerConfig.ip) containersWithIPs;

      # Get a list of all defined IPs across pods
      podsWithIPs = lib.filterAttrs (_: v: v.podConfig ? ip && v.podConfig.ip != null && v.podConfig.ip != "") config.virtualisation.quadlet.pods;
      podIps = lib.mapAttrsToList (_: v: v.podConfig.ip) podsWithIPs;

      allIps = containerIps ++ podIps;
      uniqueIps = lib.unique allIps;
      duplicates = lib.filter (ip: (builtins.length (lib.filter (i: i == ip) allIps)) > 1) uniqueIps;
    in [
      {
        assertion = builtins.length allIps == builtins.length uniqueIps;
        message = "Duplicate IP addresses found across virtualisation.quadlet containers and pods: ${builtins.concatStringsSep ", " duplicates}. Please ensure each container/pod has a unique IP address.";
      }
    ];
  };
}
