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

    imageVersionPostgres = mkOption {
      type = types.str;
      default = "alpine3.23";
      description = "The PostgreSQL container image tag/version.";
    };

    imageVersionRedisValkey = mkOption {
      type = types.str;
      default = "alpine3.23";
      description = "The specific container image tag/version to deploy for redis.";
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
    anyStackEnabled =
      config.hmStacks
      |> attrValues
      |> any (s: s.enable or false);
  in
    mkMerge [
      {
        # Add stackCommon to _module.args so it can be used by all stacks
        _module.args.stackCommon = config.hmStacks.common;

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
            PartOf = optional config.hmStacks.authelia.enable "authelia-main.service";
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
                  if curl -skfL --max-time 5 "$AUTH_URL/.well-known/openid-configuration" >/dev/null 2>&1 \
                     || curl -skfL --max-time 5 "$AUTH_URL/api/health" >/dev/null 2>&1; then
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

        systemd.user.services.wait-for-crowdsec = mkIf (
          (config.hmStacks.crowdsec.enable or false)
          && (config.hmStacks.crowdsec.traefikBouncer.enable or false)
          && !(config.hmStacks.crowdsec.remoteAgent.enable or false)
        ) {
          Unit = {
            Description = "Wait for CrowdSec Local API (LAPI) readiness";
            After = ["crowdsec.service"];
            Wants = ["crowdsec.service"];
            PartOf = ["crowdsec.service"];
          };
          Service = {
            Type = "oneshot";
            RemainAfterExit = true;
            ExecStart = pkgs.writeShellScript "wait-for-crowdsec" ''
              export PATH=${makeBinPath [pkgs.podman pkgs.coreutils]}:$PATH
              echo "Waiting for CrowdSec LAPI to be reachable and ready..."
              i=0
              while [ $i -lt 60 ]; do
                if podman exec crowdsec wget -q -O /dev/null http://127.0.0.1:8080/health 2>/dev/null \
                   || podman exec crowdsec curl -sf -o /dev/null http://127.0.0.1:8080/health 2>/dev/null; then
                  echo "CrowdSec LAPI is reachable and ready."
                  exit 0
                fi
                i=$((i + 1))
                echo "  attempt $i/60 — retrying in 2s..."
                sleep 2
              done
              echo "Error: CrowdSec LAPI did not become ready after 120 seconds." >&2
              exit 1
            '';
          };
        };
      })
    ];
}
