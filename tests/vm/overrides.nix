# VM-specific overrides and exclusions for auto-generated stack integration tests.
# Stack dummy secrets live centrally in `tests/fixtures.nix`; only VM-only quirks
# (self-signed TLS, inter-stack test dependencies, RAM/disk bumps) belong here.
let
  # Reusable self-signed wildcard Traefik module for VM tests
  traefikVmModule = {
    config,
    lib,
    pkgs,
    ...
  }: let
    domain = config.hmStacks.traefik.domain;
    subdomain = "${config.hmStacks.common.subdomain}.${domain}";

    # Throwaway self-signed wildcard certificate for the test domain (replaces Let's Encrypt ACME in VM tests).
    certDir =
      pkgs.runCommand "hm-stacks-test-certs" {
        nativeBuildInputs = [pkgs.openssl];
      } ''
        mkdir -p "$out"
        openssl req -x509 -newkey rsa:2048 -nodes \
          -keyout "$out/wildcard.key" \
          -out "$out/wildcard.crt" \
          -days 30 \
          -subj "/CN=*.${domain}" \
          -addext "subjectAltName=DNS:${domain},DNS:*.${domain},DNS:*.${subdomain}" \
          -addext "basicConstraints=critical,CA:TRUE"
      '';
  in {
    _module.args.selfSignedCertDir = certDir;

    hmStacks.traefik = {
      enable = true;
      domain = lib.mkDefault "example.com";
      acmeChallenge = lib.mkDefault "none";
      extraDynamicConfig.tls.certificates = [
        {
          certFile = "/etc/traefik/certs/wildcard.crt";
          keyFile = "/etc/traefik/certs/wildcard.key";
        }
      ];
    };

    virtualisation.quadlet.containers.traefik.containerConfig.volumes = [
      "${certDir}:/etc/traefik/certs:ro"
    ];
  };
in {
  # All non-template stacks (including dormant/unused ones) are tested; only
  # stacks requiring special host hardware (GPU/USB controllers) are skipped for now.
  excludedStacks = [
    "llama-cpp"
    "ollama"
    "zigbee2mqtt"
    "zwave-js-ui"
  ];

  # Per-stack VM dependency & resource overrides, parameterized by `baseModules`
  # (each stack's auto-generated fixture module from `scenarios.nix`).
  mkStackOverrides = baseModules: {
    alertmanager = {lib, ...}: {
      imports = [baseModules.ntfy];
      hmStacks.common.ntfyUrl = lib.mkDefault "http://ntfy:80";
    };

    alloy = {lib, ...}: {
      imports = [baseModules.socket-proxy];
      # Satisfy Alloy's sink assertion; loki.write buffers/retries asynchronously while /-/ready remains 200.
      hmStacks.common.lokiUrl = lib.mkDefault "http://127.0.0.1:3100";
    };

    authelia = {
      lib,
      dummySecretFile,
      dummyClientSecretHashFile,
      dummyRsaKeyFile,
      ...
    }: {
      imports = [
        baseModules.traefik
        baseModules.lldap
      ];

      hmStacks.authelia = {
        sessionProvider = lib.mkDefault "redis";
        oidc = {
          enable = lib.mkDefault true;
          hmacSecret = dummySecretFile;
          jwksRsaKey = dummyRsaKeyFile;
          defaultClientSecret = dummySecretFile;
          defaultClientSecretHash = dummyClientSecretHashFile;
          clients.dummy = {
            public = true;
            authorization_policy = "two_factor";
            redirect_uris = ["https://dummy.example.com/callback"];
          };
        };
      };
    };

    crowdsec = {lib, ...}: {
      imports = [
        baseModules.traefik
        baseModules.socket-proxy
      ];
      hmStacks.crowdsec.acquis.enable = lib.mkDefault true;
    };

    dynacat = {
      imports = [baseModules.socket-proxy];
    };

    forgejo = {lib, ...}: {
      hmStacksTests.memorySize = lib.mkDefault 3072;
    };

    forgejo-runner = {lib, ...}: {
      imports = [baseModules.socket-proxy];
      hmStacks.forgejo-runner.instanceUrl = lib.mkDefault "http://127.0.0.1:3000";
      # Smoke-test gomplate config rendering, secret mount, and binary without booting a full Forgejo server.
      virtualisation.quadlet.containers.forgejo-runner.containerConfig.exec = lib.mkForce ''sh -c 'test -r /etc/forgejo-runner/config.yaml && test -r /run/secrets/runner_token && /bin/forgejo-runner --version && exec sleep infinity' '';
    };

    frpc = {
      config,
      lib,
      ...
    }: {
      imports = [
        baseModules.traefik
        baseModules.frps
      ];
      hmStacks.frpc.serverAddr = lib.mkForce "frps";
      virtualisation.quadlet.containers.frps.containerConfig.networks = [
        config.hmStacks.traefik.network.name
      ];
    };

    maddy = {
      config,
      pkgs,
      ...
    }: let
      dummyMaddyConf = pkgs.writeText "dummy-maddy.conf" ''
        $(hostname) = mx.example.com
        $(primary_domain) = example.com
        $(local_domains) = $(primary_domain)

        tls off
        storage.imapsql local_mailboxes {
            driver sqlite3
            dsn imapsql.db
        }
        smtp tcp://0.0.0.0:25 {
            hostname $(hostname)
            deliver_to &local_mailboxes
        }
        openmetrics tcp://0.0.0.0:9749 {
        }
      '';
    in {
      virtualisation.quadlet.containers.maddy.stack-files = [
        "${dummyMaddyConf}:${config.hmStacks.common.stacksDataDir}/maddy/maddy.conf:0640"
      ];
    };

    openobserve = {lib, ...}: {
      # OpenObserve v1.3+ enforces a 256 MB minimum per DataFusion pool (~2 GB RAM is below threshold)
      hmStacksTests.memorySize = lib.mkDefault 4096;
      # Disable standalone config provisioner wait on unseeded admin password
      hmStacks.openobserve.enableConfigProvisioning = lib.mkDefault false;
    };

    gatus = {lib, ...}: {
      imports = [baseModules.socket-proxy];
      # Gatus panics on startup if `endpoints` is empty; add a self-probe when tested standalone.
      hmStacks.gatus.extraEndpoints = lib.mkDefault [
        {
          name = "Gatus Self";
          url = "http://127.0.0.1:8080/health";
          conditions = ["[STATUS] == 200"];
        }
      ];
    };

    homepage = {
      imports = [baseModules.socket-proxy];
    };

    immich = {lib, ...}: {
      hmStacksTests = {
        memorySize = lib.mkDefault 4096;
        diskSize = lib.mkDefault 16384;
      };
    };

    otelcol-contrib = {lib, ...}: {
      imports = [
        baseModules.traefik
        baseModules.socket-proxy
      ];
      hmStacks.common.openobserveUrl = lib.mkDefault "http://127.0.0.1:5080";
    };

    pangolin = {lib, ...}: {
      hmStacksTests.memorySize = lib.mkDefault 3072;
    };

    pangolin-cli = {lib, ...}: {
      # Smoke-test secret env injection and CLI binary without booting a live Pangolin control plane.
      # Override entrypoint since the image sets ENTRYPOINT ["pangolin-cli"].
      virtualisation.quadlet.containers.pangolin-cli.containerConfig = {
        entrypoint = lib.mkForce "/bin/sh";
        exec = lib.mkForce ''-c 'test -n "$PANGOLIN_ENDPOINT" && test -n "$CLIENT_ID" && test -n "$CLIENT_SECRET" && pangolin-cli version && exec sleep infinity' '';
      };
    };

    pangolin-newt = {
      imports = [baseModules.socket-proxy];
    };

    paperless = {lib, ...}: {
      hmStacksTests = {
        memorySize = lib.mkDefault 3072;
        diskSize = lib.mkDefault 12288;
      };
    };

    podman-exporter = {
      imports = [
        baseModules.traefik
        baseModules.alloy
      ];
    };

    test = {lib, ...}: {
      hmStacksTests = {
        memorySize = lib.mkDefault 4096;
        diskSize = lib.mkDefault 12288;
      };
    };

    traefik = traefikVmModule;

    vaultwarden = {
      lib,
      dummySecretFile,
      dummyClientSecretHashFile,
      ...
    }: {
      imports = [baseModules.authelia];

      hmStacks.vaultwarden.oidc = {
        enable = lib.mkDefault true;
        clientSecret = dummySecretFile;
        clientSecretHash = dummyClientSecretHashFile;
      };
    };
  };
}
