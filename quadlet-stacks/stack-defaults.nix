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
  options,
  ...
}:
with lib; let
  systemConfig = config;
  traefikConfig = config.hmStacks.traefik;
  hasAuthRouting =
    (systemConfig.hmStacks.authelia.enable or false)
    || ((traefikConfig.edgeIngress.enable or false) && ((traefikConfig.edgeIngress.services.authelia.mode or "blocked") != "blocked"));
  timeZone = systemConfig.hmStacks.common.timeZone;
  hasSops = options ? sops;

  # Safely parse systemd/podman duration strings ("10s", "2m", "2min", "1m30s", "500ms", "1h", "30", int) to seconds.
  # Uses regex matching before `toInt` so compound or millisecond strings never cause Nix evaluation errors.
  parseDurationSec = d:
    if isInt d
    then d
    else if !isString d
    then 0
    else let
      msMatch = builtins.match "^([0-9]+)ms$" d;
      secMatch = builtins.match "^([0-9]+)s?$" d;
      minMatch = builtins.match "^([0-9]+)(m|min)$" d;
      hourMatch = builtins.match "^([0-9]+)h$" d;
      minSecMatch = builtins.match "^([0-9]+)(m|min)[[:space:]]*([0-9]+)s$" d;
    in
      if msMatch != null
      then ((toInt (head msMatch)) + 999) / 1000
      else if secMatch != null
      then toInt (head secMatch)
      else if minMatch != null
      then (toInt (head minMatch)) * 60
      else if hourMatch != null
      then (toInt (head hourMatch)) * 3600
      else if minSecMatch != null
      then (toInt (elemAt minSecMatch 0)) * 60 + (toInt (elemAt minSecMatch 2))
      else 0;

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
          After = optional hasSops "sops-nix.service";
        };

        serviceConfig = {
          Environment = [
            "PATH=/run/wrappers/bin:/run/current-system/sw/bin:/usr/bin:/bin"
          ];
        };

        podConfig = {
          # Multi-container stacks (Immich, Paperless, Forgejo, Authelia) intentionally run inside a Podman pod
          # attached to traefik-proxy so member containers share `userns = "keep-id"`, shared secret mounts,
          # atomic systemd pod lifecycle, and low-latency loopback (127.0.0.1) IPC.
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

    isEdgePublic = (traefikConfig.edgeIngress.services.${stackName}.mode or "") == "public";

    # Attach standalone containers to traefik-proxy only when routed, statically addressed, or scraped (never host-networked)
    needsTraefikNetwork =
      !config.meta.hostNetwork
      && (
        (config.traefik-ext.enable or false)
        || (config.meta.ip != null)
        || (config.alloy-ext.metricsEnabled or false)
      );

    # Dynamically compute health check startup budget and systemd crash-loop window.
    # Why dynamic instead of static (e.g. StartLimitIntervalSec = 300):
    # - With `healthOnFailure = "kill"`, each failed startup attempt takes `startupWindowSec + restartSec`
    #   (e.g. 65s default, 155s for Immich). A static 300s window is shorter than 5 slow failure cycles
    #   (5 * 65s = 325s), causing attempts to age out of the sliding window before `StartLimitBurst = 5`
    #   can ever trip (resulting in infinite crash-loops).
    # - `TimeoutStartSec` adds 180s to `startupWindowSec` to accommodate `autoUpdate = "registry"`
    #   image pulls during `ExecStart` before the healthcheck window begins.
    retries = defaultTo 0 (config.containerConfig.healthStartupRetries or null);
    intervalSec = parseDurationSec (defaultTo "0s" (config.containerConfig.healthStartupInterval or null));
    startupWindowSec =
      if retries > 0 && intervalSec > 0
      then retries * intervalSec
      else 60;

    startLimitBurst = 5;
    restartSec = parseDurationSec (defaultTo "5s" (config.serviceConfig.RestartSec or null));

    # burst * (startupWindow + restartSec) + 20% margin, never below 180s
    calcIntervalSec = max 180 (
      startLimitBurst * (startupWindowSec + restartSec) * 12 / 10
    );

    alertTiers = systemConfig.hmStacks.common.alertTiers or {};
    hasNameTier = alertTiers ? ${name};
    hasStackTier = alertTiers ? ${stackName};
    hasTierOverride = hasNameTier || hasStackTier;
    resolvedTierOverride =
      if hasNameTier
      then alertTiers.${name}
      else alertTiers.${stackName};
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
        default = isEdgePublic;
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

      hostNetwork = mkOption {
        type = types.bool;
        default = false;
        description = ''
          Whether this container uses the host network namespace (`networks = ["host"]`).
          When true, skips automatic `traefik-proxy` and `addHosts` injection.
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

      alertTier = mkOption {
        type = types.enum [5 4 3 2 0];
        default = let
          parentMain = "${config.meta.parent}-main";
        in
          if config.meta.parent != null && config.meta.parent != name
          then
            if systemConfig.virtualisation.quadlet.containers ? ${parentMain}
            then systemConfig.virtualisation.quadlet.containers.${parentMain}.meta.alertTier
            else if systemConfig.virtualisation.quadlet.containers ? ${config.meta.parent}
            then systemConfig.virtualisation.quadlet.containers.${config.meta.parent}.meta.alertTier
            else 4
          else 4;
        description = ''
          Alert promotion/demotion tier (5, 4, 3, 2, 0) aligned with ntfy priorities:
          - 5: Urgent / immediate (critical -> 5, warning -> 4, info -> 3)
          - 4: High / hourly (critical -> 4, warning -> 3, info -> 2)
          - 3: Default / daily (critical -> 3, warning -> 2, info -> dropped)
          - 2: Low / weekly (critical -> 2, warning -> dropped, info -> dropped)
          - 0: Silenced (log alerts disabled; Gatus uptime remains active at priority 3)
        '';
      };

      gatusAlertTier = mkOption {
        type = types.enum [5 4 3];
        visible = false;
        default =
          if config.meta.alertTier >= 5
          then 5
          else if config.meta.alertTier == 4
          then 4
          else 3;
        description = ''
          Gatus uptime alert priority (5, 4, 3).
          Defaults to `meta.alertTier` clamped to a minimum floor of 3 so container downtime always alerts even when logs are silenced (0).
        '';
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

    options.healthCheck = {
      enable = mkOption {
        type = types.bool;
        default = systemConfig.hmStacks.common.healthCheck.enable;
        description = "Enable Quadlet container health checks for this container.";
      };
    };

    config = mkMerge [
      {
        # Exact container name (850) beats stack/pod name (900), which beats stack module mkDefault (1000)
        meta.alertTier = mkIf hasTierOverride (
          mkOverride (
            if hasNameTier
            then 850
            else 900
          )
          resolvedTierOverride
        );

        alloy-ext.loggingEnable = mkDefault (config.meta.logging && (systemConfig.hmStacks.alloy.enable or false));

        autoStart = mkDefault isNotPOD;

        unitConfig = {
          After = optional hasSops "sops-nix.service";

          StartLimitBurst = mkDefault startLimitBurst;
          StartLimitIntervalSec = mkDefault (toString calcIntervalSec);
        };

        # Service settings: inject PATH with wrappers for rootless podman newuidmap support.
        # Restart settings apply to standalone containers only (pod service manages pod restarts).
        serviceConfig =
          {
            Environment = [
              "PATH=/run/wrappers/bin:/run/current-system/sw/bin:/usr/bin:/bin"
            ];

            TimeoutStartSec = mkDefault (max 300 (startupWindowSec + 180));
          }
          // optionalAttrs isNotPOD {
            Restart = mkDefault "on-failure"; # always on-failure on-abnormal
            RestartSec = mkDefault "5s";
          };

        containerConfig = {
          autoUpdate = mkDefault "registry";
          # NOTE: Do NOT set `runInit = true` here by default.
          # Images with internal process supervisors (e.g., s6-overlay in paperless, linuxserver/*, home-assistant)
          # require running as PID 1. Injecting Podman's catatonit/tini sub-init breaks them with:
          # `s6-overlay-suexec: fatal: can only run as pid 1`.
          # Enable `runInit = true;` individually on containers that lack built-in PID 1 signal/zombie reaping.
          #
          # Why `mkBefore` (priority 100) and not `mkDefault` (priority 1000):
          # - In Nix, `types.listOf types.str` only concatenates definitions at the same priority.
          #   Using `mkDefault` causes normal-priority definitions in `socket-proxy-ext.nix` (`["socket-proxy"]`)
          #   or stack-level `addHosts` (`openobserve`, `alloy`) to overwrite `traefik-proxy` / `auth.<domain>`
          #   instead of merging with them. `mkBefore` keeps priority 100 while ensuring `traefik-proxy` is primary.
          # - Why gated on `needsTraefikNetwork` instead of attaching every standalone container unconditionally:
          #   only containers routed by Traefik (`traefik-ext.enable`), assigned a static IP (`meta.ip`), or
          #   scraped by Alloy (`alloy-ext.metricsEnabled`, e.g. `podman-exporter`) belong on `traefik-proxy`.
          #   Leaving `socket-proxy` and host-networked stacks (`homeassistant`, `matter-server`) off avoids
          #   exposing internal helper networks/sockets to all web-facing containers.
          networks = mkMerge [
            (mkIf config.meta.hostNetwork (mkDefault ["host"]))
            (mkIf ((traefikConfig.enable or false) && isNotPOD && needsTraefikNetwork) (
              mkBefore [
                (
                  if config.meta.ip != null
                  then "${traefikConfig.network.name}:ip=${config.meta.ip}"
                  else traefikConfig.network.name
                )
              ]
            ))
          ];
          addHosts = mkIf ((traefikConfig.enable or false) && isNotPOD && needsTraefikNetwork) (
            mkBefore
            # Exclude traefik itself so ForwardAuth never hairpins back into local :443
            (optional (hasAuthRouting && name != "traefik") "auth.${traefikConfig.domain}:169.254.1.2")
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

      # Health check defaults: when enabled and healthCmd is configured,
      # apply recommended baseline timing, kill policy, and systemd readiness notification.
      (mkIf (config.healthCheck.enable && config.containerConfig.healthCmd != null && config.containerConfig.healthCmd != "") {
        containerConfig = {
          healthStartupCmd = mkDefault config.containerConfig.healthCmd;
          healthStartupInterval = mkDefault "5s";
          healthStartupRetries = mkDefault 12; # 5s * 12 = 60s window
          healthStartupTimeout = mkDefault "5s";

          healthInterval = mkDefault systemConfig.hmStacks.common.healthCheck.interval;
          healthRetries = mkDefault 3;
          healthTimeout = mkDefault "10s";
          healthOnFailure = mkDefault "kill";
          notify = mkDefault "healthy";
        };
      })

      # When disabled, strip healthCmd and healthStartupCmd so Quadlet does not emit HealthCmd
      (mkIf (!config.healthCheck.enable) {
        containerConfig = {
          healthCmd = mkForce null;
          healthStartupCmd = mkForce null;
          notify = mkForce null;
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

      hostNetworkConflicts = attrNames (
        filterAttrs (
          _: c: let
            nets = c.containerConfig.networks or [];
          in
            elem "host" nets && length nets > 1
        )
        config.virtualisation.quadlet.containers
      );
    in [
      {
        assertion = podsWithMultipleContainerIps == [];
        message = "Multiple containers in the same pod are attempting to set meta.ip for pod(s): ${concatStringsSep ", " podsWithMultipleContainerIps}. A pod can only have one static IP.";
      }
      {
        assertion = builtins.length allIps == builtins.length uniqueIps;
        message = "Duplicate IP addresses found across virtualisation.quadlet containers and pods: ${concatStringsSep ", " duplicates}. Please ensure each container/pod has a unique IP address.";
      }
      {
        assertion = hostNetworkConflicts == [];
        message = "Containers with \"host\" networking cannot also join bridge networks (${concatStringsSep ", " hostNetworkConflicts}). Set `meta.hostNetwork = true` instead of overriding `containerConfig.networks`.";
      }
    ];
  };
}
