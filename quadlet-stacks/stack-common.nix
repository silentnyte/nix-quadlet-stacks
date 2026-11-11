{
  config,
  lib,
  systemInfo,
  pkgs,
  hmUser,
  ...
}:
with lib; let
  cfg = config.hmStacks.common;
in {
  options.hmStacks.common = {
    package = mkPackageOption pkgs "podman" {};

    stacksConfigDir = mkOption {
      type = types.path;
      # default = "${systemInfo.persistStorageDir}/home/vops/stacks/config";
      default = "${config.home.homeDirectory}/stacks/config";
      description = "Local directory for stack configs";
    };

    stacksDataDir = mkOption {
      type = types.path;
      # default = "${systemInfo.persistStateDir}/home/vops/stacks/data";
      default = "${config.home.homeDirectory}/stacks/data";
      description = "Persistent directory for stack data";
    };

    stacksMediaDir = mkOption {
      type = types.path;
      default = "${systemInfo.persistMediaDir}";
      description = "Media directory for stacks";
    };

    socketLocation = mkOption {
      type = types.path;
      default = "/run/user/${toString hmUser.uid}/podman/podman.sock";
      description = "Socket location for stacks";
    };

    # renovate: datasource=docker depName=docker.io/postgres
    imageVersionPostgres = mkOption {
      type = types.str;
      default = "18-alpine3.23";
      description = "The PostgreSQL container image tag/version.";
    };

    # renovate: datasource=docker depName=docker.io/valkey/valkey
    imageVersionRedisValkey = mkOption {
      type = types.str;
      default = "9-alpine3.23";
      description = "The specific container image tag/version to deploy for redis.";
    };

    # renovate: datasource=docker depName=docker.io/library/alpine
    imageVersionAlpine = mkOption {
      type = types.str;
      default = "3.24";
      description = "The specific container image tag/version to deploy for Alpine base.";
    };

    authUrl = mkOption {
      type = types.nullOr types.str;
      default = null;
      description = "OIDC Authentication Provider URL";
    };

    ntfyUrl = mkOption {
      type = types.nullOr types.str;
      default = null;
      description = "Ntfy URL";
    };

    lokiUrl = mkOption {
      type = types.nullOr types.str;
      default = null;
      description = "Loki URL";
    };

    prometheusUrl = mkOption {
      type = types.nullOr types.str;
      default = null;
      description = "Prometheus URL";
    };

    openobserveUrl = mkOption {
      type = types.nullOr types.str;
      default = null;
      description = "OpenObserve URL";
    };

    alertmanagerUrl = mkOption {
      type = types.nullOr types.str;
      default = null;
      description = "Alertmanager URL";
    };

    grafanaUrl = mkOption {
      type = types.nullOr types.str;
      default = null;
      description = "Grafana URL";
    };

    healthCheck = {
      enable = mkOption {
        type = types.bool;
        default = true;
        description = "Global toggle for Quadlet container health checks across all stacks.";
      };

      interval = mkOption {
        type = types.str;
        default = "20m";
        description = "Default interval for continuous container health checks.";
      };
    };

    smtp = {
      host = mkOption {
        type = types.nullOr types.str;
        default = null;
        description = "SMTP server hostname or path to secret file containing the hostname.";
      };

      port = mkOption {
        type = types.port;
        default = 587;
        description = "SMTP server port or path to secret file containing the port.";
      };

      username = mkOption {
        type = types.nullOr (types.either types.str types.path);
        default = null;
        description = "SMTP username or path to secret file containing the username.";
      };

      password = mkOption {
        type = types.nullOr types.path;
        default = null;
        description = "Path to sops secret file containing the SMTP password.";
      };

      fromAddress = mkOption {
        type = types.nullOr (types.either types.str types.path);
        default = null;
        description = "Default sender email address or path to secret file containing the sender address.";
      };

      fromName = mkOption {
        type = types.nullOr types.str;
        default = "Administrator";
        description = "Default sender name or path to secret file containing the sender name.";
      };

      address = mkOption {
        type = types.nullOr types.str;
        default = null;
        description = "Full SMTP address URL for services like Authelia (e.g. submission://smtp.gmail.com:587 or path to secret).";
      };
    };
  };

  config = let
    utils = pkgs.callPackage ../lib {inherit config;};
    anyStackEnabled =
      config.hmStacks
      |> attrValues
      |> any (s: s.enable or false);
  in
    mkMerge [
      {
        # Add stackCommon and helpers to _module.args so they can be used by all stacks
        _module.args.stackCommon = config.hmStacks.common;
        _module.args.mkSettingsOption = utils.mkSettingsOption;
        _module.args.linesFormat = utils.linesFormat;
        _module.args.haYaml = utils.haYaml;

        hmStacks.common.smtp.address = mkDefault (
          if cfg.smtp.host != null
          then "submission://${toString cfg.smtp.host}:${toString cfg.smtp.port}"
          else null
        );
      }
      (mkIf anyStackEnabled {
        services.podman = {
          enable = true;
          inherit (cfg) package;

          settings.containers.network.dns_bind_port = 1153;
        };

        systemd.user.sockets.podman = {
          Install.WantedBy = ["sockets.target"];
          Socket = {
            SocketMode = "0660";
            ListenStream = cfg.socketLocation;
          };
        };
        systemd.user.services.podman = {
          Install.WantedBy = ["default.target"];
          Service = {
            Delegate = true;
            Type = "exec";
            KillMode = "process";
            Environment = [
              "LOGGING=--log-level=info"
              # Required for rootless Podman to locate newuidmap and newgidmap wrappers (in /run/wrappers/bin)
              # at boot. A direct PATH injection is needed because the generated service drop-in (overrides.conf)
              # overrides and discards systemd's global DefaultEnvironment.
              # "PATH=/run/wrappers/bin:/run/current-system/sw/bin:/usr/bin:/bin"
            ];
            ExecStart = "${getExe cfg.package} $LOGGING system service";
          };
        };

        systemd.user.services.wait-for-dns = {
          Unit = {
            Description = "Wait for DNS resolution";
            After =
              [
                "podman-user-wait-network-online.service"
              ]
              ++ (optional config.hmStacks.blocky.enable "blocky.service");
            Wants =
              [
                "podman-user-wait-network-online.service"
              ]
              ++ (optional config.hmStacks.blocky.enable "blocky.service");
            PartOf = optional config.hmStacks.blocky.enable "blocky.service";
          };
          Service = {
            Type = "oneshot";
            RemainAfterExit = true;
            ExecStart = pkgs.writeShellScript "wait-for-dns" ''
              export PATH=${makeBinPath [pkgs.glibc.getent pkgs.coreutils]}:$PATH
              HOST="plugins.traefik.io"
              echo "Waiting for DNS resolution of $HOST..."
              i=0
              while [ $i -lt 30 ]; do
                if getent hosts "$HOST" >/dev/null 2>&1; then
                  echo "DNS resolved for $HOST"
                  exit 0
                fi
                i=$((i+1))
                sleep 1
              done
              echo "Error: DNS resolution for $HOST failed after 30 seconds." >&2
              exit 1
            '';
          };
        };

        systemd.user.services.wait-for-auth = {
          Unit = {
            Description = "Wait for Authelia/Auth service readiness";
            After =
              [
                "wait-for-dns.service"
              ]
              ++ (optional config.hmStacks.authelia.enable "authelia-main.service");
            Wants =
              [
                "wait-for-dns.service"
              ]
              ++ (optional config.hmStacks.authelia.enable "authelia-main.service");
            # PartOf = optional config.hmStacks.authelia.enable "authelia-main.service";
          };
          Service = {
            Type = "oneshot";
            RemainAfterExit = true;
            ExecStart = pkgs.writeShellScript "wait-for-auth" ''
              export PATH=${makeBinPath [pkgs.curl pkgs.coreutils]}:$PATH
              AUTH_URL="${
                if cfg.authUrl != null
                then cfg.authUrl
                else ""
              }"
              if [ -n "$AUTH_URL" ]; then
                echo "Waiting for Auth URL $AUTH_URL to be reachable and ready..."
                i=0
                while [ $i -lt 60 ]; do
                  if curl -skfL --connect-timeout 2 --max-time 3 "$AUTH_URL/api/health" >/dev/null 2>&1 \
                     || curl -skfL --connect-timeout 2 --max-time 3 "$AUTH_URL/.well-known/openid-configuration" >/dev/null 2>&1; then
                    echo "Auth service is reachable and ready."
                    exit 0
                  fi
                  i=$((i + 1))
                  echo "  attempt $i/60 — retrying in 2s..."
                  sleep 2
                done
                echo "Error: Auth service at $AUTH_URL did not become ready after 120 seconds." >&2
                exit 1
              fi
              exit 0
            '';
          };
        };

        systemd.user.services.wait-for-crowdsec =
          mkIf (
            (config.hmStacks.crowdsec.enable or false)
            && (
              (config.hmStacks.crowdsec.traefikBouncer.enable or false)
              || (config.hmStacks.crowdsec.remoteAgent.enable or false)
            )
          ) {
            Unit = {
              Description = "Wait for CrowdSec LAPI readiness";
              After =
                if config.hmStacks.crowdsec.remoteAgent.enable
                then ["wait-for-dns.service"]
                else ["crowdsec.service"];
              Wants =
                if config.hmStacks.crowdsec.remoteAgent.enable
                then ["wait-for-dns.service"]
                else ["crowdsec.service"];
              PartOf = optional (!config.hmStacks.crowdsec.remoteAgent.enable) "crowdsec.service";
            };
            Service = {
              Type = "oneshot";
              RemainAfterExit = true;
              ExecStart =
                if config.hmStacks.crowdsec.remoteAgent.enable
                then
                  pkgs.writeShellScript "wait-for-crowdsec" ''
                    export PATH=${makeBinPath [pkgs.curl pkgs.coreutils]}:$PATH
                    LAPI_URL="${config.hmStacks.crowdsec.lapiScheme}://${config.hmStacks.crowdsec.lapiHost}"
                    echo "Waiting for remote CrowdSec LAPI at $LAPI_URL to be reachable..."
                    i=0
                    while [ $i -lt 60 ]; do
                      CODE=$(curl -skL --connect-timeout 2 --max-time 3 -o /dev/null -w "%{http_code}" "$LAPI_URL/health" 2>/dev/null || true)
                      if [ "$CODE" = "200" ] || [ "$CODE" = "401" ] || [ "$CODE" = "403" ]; then
                        echo "Remote CrowdSec LAPI is reachable (HTTP $CODE)."
                        exit 0
                      fi
                      CODE=$(curl -skL --connect-timeout 2 --max-time 3 -o /dev/null -w "%{http_code}" "$LAPI_URL/v1/heartbeat" 2>/dev/null || true)
                      if [ "$CODE" = "200" ] || [ "$CODE" = "401" ] || [ "$CODE" = "403" ]; then
                        echo "Remote CrowdSec LAPI is reachable (HTTP $CODE)."
                        exit 0
                      fi
                      i=$((i+1))
                      echo "  attempt $i/60 — retrying in 2s..."
                      sleep 2
                    done
                    echo "Error: Remote CrowdSec LAPI at $LAPI_URL did not become ready after 120 seconds." >&2
                    exit 1
                  ''
                else
                  # Local CrowdSec container is configured with Notify=healthy in Quadlet,
                  # so systemd only marks crowdsec.service active once its health check succeeds.
                  # Since this unit has After = ["crowdsec.service"], local CrowdSec is already healthy.
                  pkgs.writeShellScript "wait-for-crowdsec" ''
                    echo "Local CrowdSec LAPI is healthy (guaranteed by systemd dependency on crowdsec.service with Notify=healthy)."
                    exit 0
                  '';
            };
          };
      })
    ];
}
