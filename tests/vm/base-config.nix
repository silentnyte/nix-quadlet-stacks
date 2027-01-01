# NixOS base configuration for rootless Podman (quadlet-nix) VM integration tests.
{
  home-manager,
  self,
}: {
  config,
  lib,
  pkgs,
  ...
}:
with lib; let
  cfg = config.hmStacksTest;
  hmCfg = config.home-manager.users.ci;
  traefikCfg = hmCfg.hmStacks.traefik;
  commonCfg = hmCfg.hmStacks.common;

  containerUnits = map (name: "${name}.service") (
    attrNames hmCfg.virtualisation.quadlet.containers
  );
  podUnits = map (name: "${name}-pod.service") (
    attrNames hmCfg.virtualisation.quadlet.pods
  );
  socketUnits = map (name: "${name}.socket") (
    attrNames hmCfg.systemd.user.sockets
  );

  units = unique (
    (
      if cfg.expectedUnits == null
      then podUnits ++ containerUnits
      else cfg.expectedUnits
    )
    ++ hmCfg.hmStacksTests.extraExpectedUnits
    ++ cfg.extraExpectedUnits
  );

  # Containers to HTTP-probe once systemd units are stable.
  # - When Traefik is enabled: probe containers with `traefik-ext.enable`.
  # - When Traefik is disabled: probe containers declaring `meta.port` via their own netns.
  probeContainers =
    filterAttrs (
      _name: c:
        cfg.checkUrls
        && (
          if traefikCfg.enable
          then c.traefik-ext.enable or false
          else (c.meta.port or "") != "" && (c.meta.healthPath or "") != ""
        )
    )
    hmCfg.virtualisation.quadlet.containers;

  # Format: <mode> <container> <url_or_port> <health_path> <traefik_service_ref> <extra_codes_csv>
  mkProbeEntry = name: c: let
    healthPath =
      if (c.meta.healthPath or "") != ""
      then c.meta.healthPath
      else "/";
    extraCodes = concatStringsSep "," (hmCfg.hmStacksTests.extraAllowedHttpCodes.${name} or []);
    extraCodesField =
      if extraCodes == ""
      then "-"
      else extraCodes;
  in
    if traefikCfg.enable
    then let
      serviceRef = "${c.traefik-ext.serviceName}@${traefikCfg.provider}";
    in "traefik ${name} ${c.traefik-ext.url}${healthPath} ${healthPath} ${serviceRef} ${extraCodesField}"
    else "internal ${name} ${c.meta.port} ${healthPath} - ${extraCodesField}";

  # Declarative backup-ext verification entries:
  # - `sqlite <container> <path_or_glob>` -> verify matched files are readable by host user `ci`
  # - `postgres <container> <user>` -> verify `pg_dumpall -U <user> --globals-only` succeeds
  backupEntries = concatLists (
    mapAttrsToList (
      name: c:
        if !(c.backup-ext.enable or false)
        then []
        else if c.backup-ext.type == "sqlite"
        then map (p: "sqlite ${name} ${p}") c.backup-ext.paths
        else if c.backup-ext.type == "postgres"
        then ["postgres ${name} ${c.backup-ext.user}"]
        else []
    )
    hmCfg.virtualisation.quadlet.containers
  );

  # Auto-exclude host volume paths explicitly marked with `:U` / `,U` (Podman subuid chown,
  # e.g. keep-id pod Postgres/Valkey volumes) from the 1000:100 ownership audit.
  extractAutoChownHostPaths = volumes:
    concatLists (
      map (
        vol: let
          parts = splitString ":" vol;
          opts =
            if length parts >= 3
            then splitString "," (elemAt parts 2)
            else [];
        in
          optional (elem "U" opts) (elemAt parts 0)
      )
      volumes
    );

  ownershipExcludePaths = unique (
    (concatLists (mapAttrsToList (_: c: extractAutoChownHostPaths (c.containerConfig.volumes or [])) hmCfg.virtualisation.quadlet.containers))
    ++ (concatLists (mapAttrsToList (_: p: extractAutoChownHostPaths (p.podConfig.volumes or [])) hmCfg.virtualisation.quadlet.pods))
    ++ hmCfg.hmStacksTests.ownershipExcludePaths
  );

  # Auto-map all Traefik hostnames (and authUrl host) to the VM IP so host-side
  # readiness checks (`wait-for-auth.service`) and `curl` resolve without external DNS.
  traefikHosts = unique (
    filter (h: h != "" && hasInfix "." h) (
      (mapAttrsToList (_: c: c.traefik-ext.host or "") hmCfg.virtualisation.quadlet.containers)
      ++ optionals traefikCfg.enable [
        traefikCfg.domain
        "traefik.${commonCfg.subdomain}.${traefikCfg.domain}"
      ]
      ++ optional (hmCfg.hmStacks.authelia.enable or false) "auth.${traefikCfg.domain}"
    )
  );
in {
  options.hmStacksTest = {
    homeManagerModules = mkOption {
      type = types.listOf types.raw;
      default = [];
      description = "Home Manager modules for the `ci` test user.";
    };

    expectedUnits = mkOption {
      type = types.nullOr (types.listOf types.str);
      default = null;
      description = ''
        Systemd user service units that must reach a stable `active (running)` state.
        When `null`, derived from `virtualisation.quadlet.pods` and `.containers`.
        Set to `[]` to skip unit checks.
      '';
    };

    extraExpectedUnits = mkOption {
      type = types.listOf types.str;
      default = [];
      description = "Additional systemd user units appended to `expectedUnits`.";
    };

    checkUrls = mkOption {
      type = types.bool;
      default = true;
      description = "Whether to run HTTP health probes and Traefik API verification.";
    };

    waitTimeout = mkOption {
      type = types.int;
      default = 600;
      description = "Shared timeout in seconds for all expected units to become active.";
    };

    stabilityGrace = mkOption {
      type = types.int;
      default = 30;
      description = "Seconds running units must remain stable without restarting.";
    };

    urlTimeout = mkOption {
      type = types.int;
      default = 60;
      description = "Shared timeout in seconds for Traefik API and HTTP health probes.";
    };

    diskSize = mkOption {
      type = types.nullOr types.int;
      default = null;
      description = "VM disk size in MiB. `null` defers to `hmStacksTests.diskSize`.";
    };

    memorySize = mkOption {
      type = types.nullOr types.int;
      default = null;
      description = "VM memory size in MiB. `null` defers to `hmStacksTests.memorySize`.";
    };

    registryMirror = mkOption {
      type = types.nullOr types.str;
      default = null;
      description = "Optional docker.io pull-through mirror host:port for containers/registries.conf.";
    };
  };

  imports = [
    home-manager.nixosModules.home-manager
  ];

  config = {
    environment.systemPackages = with pkgs; [
      curl
      jq
      util-linux
    ];

    environment.etc = {
      "hm-stacks-test/check.sh" = {
        source = ./check.sh;
        mode = "0755";
      };

      "hm-stacks-test/check.conf".text = ''
        WAIT_TIMEOUT=${toString cfg.waitTimeout}
        STABILITY_GRACE=${toString cfg.stabilityGrace}
        URL_TIMEOUT=${toString cfg.urlTimeout}
        VM_ADDRESS=${config.networking.primaryIPAddress}
        TRAEFIK_ENABLED=${
          if traefikCfg.enable
          then "true"
          else "false"
        }
        CHECK_URLS=${
          if cfg.checkUrls
          then "true"
          else "false"
        }
        CHECK_OWNERSHIP=${
          if hmCfg.hmStacksTests.checkOwnership
          then "true"
          else "false"
        }
        EXPECTED_UID=${toString commonCfg.uid}
        EXPECTED_GID=${toString commonCfg.gid}
        STACKS_DATA_DIR=${toString commonCfg.stacksDataDir}
        STACKS_CONFIG_DIR=${toString commonCfg.stacksConfigDir}
        COLLECT_ALL_FAILURES=${
          if hmCfg.hmStacksTests.collectAllFailures || hmCfg.hmStacksTests.expectedFailures != []
          then "true"
          else "false"
        }
      '';

      "hm-stacks-test/expected-units".text = concatStringsSep "\n" units;
      "hm-stacks-test/expected-sockets".text = concatStringsSep "\n" socketUnits;
      "hm-stacks-test/probes".text = concatStringsSep "\n" (
        mapAttrsToList mkProbeEntry probeContainers
      );
      "hm-stacks-test/backups".text = concatStringsSep "\n" backupEntries;
      "hm-stacks-test/ownership-exclude".text = concatStringsSep "\n" ownershipExcludePaths;
      "hm-stacks-test/expected-failures".text = concatStringsSep "\n" hmCfg.hmStacksTests.expectedFailures;
    };

    warnings = optional (cfg.expectedUnits == null && containerUnits == []) ''
      hmStacksTest: the test user has no quadlet containers, so no systemd units will be checked.
    '';

    # Rootless Podman user matching hmStacks.common defaults (uid=1000, gid=100)
    users.users.ci = {
      isNormalUser = true;
      uid = 1000;
      group = "users";
      extraGroups = ["systemd-journal"];
      description = "Integration test user";
      shell = pkgs.bash;
      subUidRanges = [
        {
          startUid = 100000;
          count = 65536;
        }
      ];
      subGidRanges = [
        {
          startGid = 100000;
          count = 65536;
        }
      ];
    };

    # Ensure /var/log/journal exists for Alloy journal scraping tests
    services.journald.settings.Journal.Storage = "persistent";
    systemd.tmpfiles.rules = [
      "d /var/log/journal 0755 root systemd-journal -"
    ];

    home-manager = {
      useGlobalPkgs = true;
      extraSpecialArgs = import ./dummy-values.nix pkgs;
      users.ci = {...}: {
        imports =
          [
            self.homeModules.default
            ./base-home.nix
            {
              hmStacks.common = {
                hostIP = mkDefault config.networking.primaryIPAddress;
                internalCIDRs = mkDefault [
                  "${config.networking.primaryIPAddress}/32"
                  "10.0.2.0/24"
                ];
              };
            }
          ]
          ++ cfg.homeManagerModules;
      };
    };

    # Rootless Podman host prerequisites (mirrors nsModules.nsPodman)
    virtualisation.podman = {
      enable = true;
      dockerCompat = true;
      defaultNetwork.settings.dns_enabled = true;
    };

    virtualisation.containers.containersConf.settings = {
      network.dns_bind_port = 1153;
      engine.retry = 3;
    };

    virtualisation.containers.registries.settings = mkIf (cfg.registryMirror != null) {
      registry = [
        {
          location = "docker.io";
          mirror = [
            {
              location = cfg.registryMirror;
              insecure = true;
            }
          ];
        }
      ];
    };

    security.allowUserNamespaces = true;
    boot.kernelModules = [
      "tun"
      "wireguard"
    ];
    boot.kernel.sysctl = {
      "net.ipv4.ip_unprivileged_port_start" = 0;
    };

    # Ensure user systemd has security wrappers (newuidmap/newgidmap) in PATH
    systemd.user.settings.Manager.DefaultEnvironment = "PATH=/run/wrappers/bin:/run/current-system/sw/bin:/usr/bin:/bin";

    # Pull in network-online.target so podman-user-wait-network-online.service does not stall
    systemd.targets.network-online.wantedBy = ["multi-user.target"];
    systemd.services."wait-for-network-marker" = {
      description = "Pull in network-online.target for rootless Podman network readiness";
      wantedBy = ["default.target"];
      wants = ["network-online.target"];
      serviceConfig.Type = "oneshot";
      script = "true";
    };

    # QEMU user networking provides DNS via host through 10.0.2.3
    networking.nameservers = ["10.0.2.3"];
    networking.hosts = mkIf (traefikHosts != []) {
      ${config.networking.primaryIPAddress} = traefikHosts;
    };

    virtualisation = {
      # Multi-vCPU prevents single-core starvation during multi-GB image extraction (n8n, immich, paperless, pangolin).
      cores = mkDefault 4;
      memorySize = mkDefault (
        if cfg.memorySize != null
        then cfg.memorySize
        else hmCfg.hmStacksTests.memorySize
      );
      diskSize = mkDefault (
        if cfg.diskSize != null
        then cfg.diskSize
        else hmCfg.hmStacksTests.diskSize
      );
    };

    system.stateVersion = "26.11";
  };
}
