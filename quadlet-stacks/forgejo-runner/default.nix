# Stack docs: <https://forgejo.org/docs/latest/admin/actions/>
{
  config,
  lib,
  pkgs,
  hmUser,
  stackCommon,
  mkSettingsOption,
  ...
}:
with lib; let
  stack = "forgejo-runner";
  stackMeta = {
    displayName = "Forgejo Runner";
    group = "Web Apps";
    description = "Actions runner for Forgejo";
  };

  cfg = config.hmStacks.${stack};
  appCfg = config.virtualisation.quadlet.containers.${stack};
  dataDir = "${stackCommon.stacksDataDir}/${stack}";
  nixCacheDir = "${dataDir}/nix-cache";
  nixBinaryCacheDir = "${dataDir}/nix-binary-cache";
  runtimeConfigDir = "/run/user/${toString hmUser.uid}/${stack}";
  runtimeConfigPath = "${runtimeConfigDir}/config.yaml";

  yaml = pkgs.formats.yaml {};
  utils = pkgs.callPackage ../../lib {inherit config;};
  hasPrimaryConnection = cfg.instanceUrl != null && cfg.uuid != null && cfg.token != null;
  hasCustomConfigFile = !(isAttrs cfg.settings);

  # Render config.yaml into tmpfs at startup so the sops-managed UUID never hits persistent disk
  provisionConfigScript = utils.mkGomplateScript {
    name = "forgejo-runner-config";
    templateFile = cfg.settings;
    inherit runtimeConfigPath;
    gomplateArgs = ["--left-delim" "[[" "--right-delim" "]]"];
  };
in {
  options.hmStacks.${stack} = {
    enable = mkEnableOption stackMeta.displayName;

    # renovate: datasource=docker depName=data.forgejo.org/forgejo/runner
    imageVersion = mkOption {
      type = types.str;
      default = "12.13.3";
      description = "The specific container image tag/version to deploy.";
    };

    instanceUrl = mkOption {
      type = types.nullOr types.str;
      default =
        if config.hmStacks.forgejo.enable
        then config.virtualisation.quadlet.containers.forgejo-main.meta.externalUrl
        else null;
      example = "https://git.example.com";
      description = "URL of the Forgejo instance for the primary connection. Defaults to the local `forgejo` stack external URL when enabled.";
    };

    uuid = mkOption {
      type = types.nullOr types.path;
      default = null;
      example = config.sops.secrets."${stack}/uuid".path;
      description = "Path to the sops-managed runner UUID secret file for the primary connection, rendered into the runtime `config.yaml` via `gomplate` (upstream lacks `uuid_url`). Pair with `token`, or omit both when defining `settings.server.connections` manually.";
    };

    token = mkOption {
      type = types.nullOr types.path;
      default = null;
      example = config.sops.secrets."${stack}/token".path;
      description = "Path to the sops-managed runner token secret file for the primary connection, mounted via `stack-secrets` and loaded through `token_url`.";
    };

    settings = mkSettingsOption {
      format = yaml;
      fileName = "config.yaml";
      description = ''
        Structured configuration settings for ${stackMeta.displayName}.
        Serialized to YAML and rendered at startup via `gomplate` to `${runtimeConfigPath}`. Override with a custom path to supply an external file.

        <https://code.forgejo.org/forgejo/runner/src/branch/main/internal/pkg/config/config.example.yaml>
      '';
    };
  };

  config = mkIf cfg.enable {
    assertions = [
      {
        assertion = hasPrimaryConnection || hasCustomConfigFile || ((cfg.settings.server.connections or {}) != {});
        message = "forgejo-runner requires either `instanceUrl`, `uuid`, and `token` to be set, at least one entry in `settings.server.connections`, or a custom `settings` file path.";
      }
      {
        assertion = (cfg.uuid == null) == (cfg.token == null);
        message = "forgejo-runner requires both `uuid` and `token` to be set together.";
      }
    ];

    hmStacks.${stack}.settings = mkDefault (import ./settings-config.nix {
      inherit stack cfg nixCacheDir nixBinaryCacheDir hasPrimaryConnection;
    });

    # Dedicated egress bridge keeps the runner off traefik-proxy while allowing outbound Forgejo access
    # (socket-proxy's network is `internal = true` and blocks all egress).
    virtualisation.quadlet.networks.${stack} = {
      networkConfig = {
        driver = "bridge";
      };
    };

    virtualisation.quadlet.containers.${stack} = {
      meta =
        stackMeta
        // {
          icon = mkDefault "forgejo";
          socketProxy = mkDefault true;
        };

      socket-proxy-ext = {
        targetLocation = "/run/podman/podman.sock";
        permissions = with config.hmStacks.socket-proxy.sections; {
          GET = [
            containersUnrestricted
            images
            networks
            volumes
            exec
            info
            events
          ];
          HEAD = [
            containersUnrestricted
          ];
          POST = [
            containersUnrestricted
            images
            networks
            volumes
            exec
          ];
          PUT = [
            containersUnrestricted
          ];
          DELETE = [
            containersUnrestricted
            images
            networks
            volumes
          ];
        };
      };

      serviceConfig.ExecStartPre = [
        "${pkgs.coreutils}/bin/mkdir -p -m 0755 ${escapeShellArgs [nixCacheDir nixBinaryCacheDir]}"
        (getExe provisionConfigScript)
      ];

      stack-secrets = mkIf hasPrimaryConnection {
        "runner_token" = {
          source = cfg.token;
        };
      };

      containerConfig = {
        image = "data.forgejo.org/forgejo/runner:${cfg.imageVersion}";

        # Upstream image sets USER 1000:1000; map host 1000:100 so config.yaml (0600) and /data stay accessible
        userns = "keep-id";
        user = "1000:100";

        networks = [stack];

        exec = "/bin/forgejo-runner daemon --config /etc/forgejo-runner/config.yaml";

        healthCmd = null;

        volumes = [
          "${dataDir}:/data:rw"
          "${runtimeConfigDir}:/etc/forgejo-runner:ro"
        ];

        environments = {
          DOCKER_HOST = appCfg.socket-proxy-ext.socketHost;
        };
      };
    };
  };
}
