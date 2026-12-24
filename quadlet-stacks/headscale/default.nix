# Stack docs: <https://headscale.net/>
#
# ### User Management
# ```bash
# # Create a user (namespace)
# podman exec -it headscale headscale users create <username>
#
# # List users
# podman exec -it headscale headscale users list
# ```
#
# ### Pre-authenticated Keys
# ```bash
# # Generate a reusable authentication key (valid for 24 hours)
# podman exec -it headscale headscale preauthkeys create --user <userid> --reusable --expiration 24h
# ```
#
# ### Client Connection
# ```bash
# # Connect a client node to Headscale
# sudo tailscale up --login-server https://hs.<domain> --authkey <preauthkey>
# ```
#
# ### Node Management
# ```bash
# # List registered nodes and their assigned Tailscale IPs
# podman exec -it headscale headscale nodes list
# ```
{
  config,
  lib,
  pkgs,
  systemInfo,
  stackCommon,
  mkSettingsOption,
  ...
}:
with lib; let
  stack = "headscale";
  stackMeta = {
    displayName = "Headscale";
    group = "Networking";
    description = "An open source, self-hosted implementation of the Tailscale coordination server";
  };

  cfg = config.hmStacks.${stack};
  appCfg = config.virtualisation.quadlet.containers.${stack};
  dataDir = "${stackCommon.stacksDataDir}/${stack}";
  configDir = "${stackCommon.stacksConfigDir}/${stack}";

  yaml = pkgs.formats.yaml {};
  json = pkgs.formats.json {};
in {
  imports = [
    ./oidc.nix
    ./service-bootstrap-users.nix
    ./service-oidc-watchdog.nix
  ];

  options.hmStacks.${stack} = {
    enable = mkEnableOption stackMeta.displayName;

    # renovate: datasource=docker depName=ghcr.io/juanfont/headscale
    imageVersion = mkOption {
      type = types.str;
      default = "v0.29.9";
      description = "The specific container image tag/version to deploy.";
    };

    stunPort = mkOption {
      type = types.port;
      default = 3478;
      description = "The UDP STUN port for NAT traversal.";
    };

    baseDomain = mkOption {
      type = types.str;
      default = "ts.${systemInfo.domain}";
      description = "Base domain used for MagicDNS.";
    };

    dns = {
      extraRecords = mkOption {
        type = types.listOf (types.submodule {
          options = {
            name = mkOption {
              type = types.str;
              description = "FQDN for the static MagicDNS record (e.g. `play.example.com`).";
            };
            type = mkOption {
              type = types.enum ["A" "AAAA"];
              default = "A";
              description = "DNS record type (`A` or `AAAA`; Tailscale MagicDNS does not support CNAMEs).";
            };
            value = mkOption {
              type = types.str;
              description = "Target IP address returned for this record.";
            };
          };
        });
        default = [];
        description = "Static A/AAAA DNS records injected into Headscale MagicDNS (`dns.extra_records`).";
      };

      splitNameservers = mkOption {
        type = types.attrsOf (types.listOf types.str);
        default = {};
        description = "Per-domain split-DNS resolver overrides (`dns.nameservers.split`) so clients route matching domains to Tailscale MagicDNS when `override_local_dns = false`.";
      };
    };

    bootstrapUsers = mkOption {
      type = types.listOf types.str;
      default = [];
      description = "Headscale usernames to idempotently create on startup (e.g. external guest users not managed via OIDC/LLDAP).";
    };

    acl = {
      enable = mkEnableOption "Headscale ACL packet filtering policy";

      extraGroups = mkOption {
        type = types.attrsOf (types.listOf types.str);
        default = {};
        description = "Additional Headscale ACL group definitions merged into the policy (e.g. `group:gamers`).";
      };

      extraTagOwners = mkOption {
        type = types.attrsOf (types.listOf types.str);
        default = {};
        description = "Additional Headscale tag ownership mappings merged into the ACL policy (e.g. `tag:gameserver`).";
      };

      extraRules = mkOption {
        type = types.listOf types.attrs;
        default = [];
        description = "Additional Headscale ACL rule objects appended to the base policy.";
      };

      file = mkOption {
        type = types.path;
        readOnly = true;
        visible = false;
        default = json.generate "acl.json" (import ./settings-acl.nix {inherit cfg;});
        description = "Generated Headscale ACL policy JSON file mounted into the container and usable by out-of-band sync helpers.";
      };
    };

    settings = mkSettingsOption {
      format = yaml;
      fileName = "config.yaml";
      description = ''
        Structured configuration settings for ${stackMeta.displayName}.
        Serialized to YAML and mounted via `stack-files`. Override with a custom path to supply an external file.

        <https://headscale.net/configuration/>
      '';
    };
  };

  config = mkIf cfg.enable {
    hmStacks.${stack}.settings = mkDefault (import ./settings-config.nix {
      inherit cfg appCfg systemInfo stackCommon lib;
    });

    virtualisation.quadlet.containers.${stack} = {
      backup-ext = {
        type = "sqlite";
        paths = ["${dataDir}/db.sqlite"];
      };

      meta =
        stackMeta
        // {
          alertTier = mkDefault 5;
          port = mkDefault "8080";
          subdomain = mkDefault "hs";
          expose = mkDefault true;
          metricsPort = mkDefault "9090";
          healthPath = mkDefault "/health";
        };

      stack-files =
        [
          "${cfg.settings}:${configDir}/config.yaml"
        ]
        ++ optional cfg.acl.enable "${cfg.acl.file}:${configDir}/acl.json";

      containerConfig = {
        image = "ghcr.io/juanfont/headscale:${cfg.imageVersion}";

        healthCmd = null;

        exec = "serve";

        publishPorts = [
          "${toString cfg.stunPort}:${toString cfg.stunPort}/udp"
        ];

        volumes = [
          "${dataDir}:/var/lib/headscale:rw"
          "${configDir}:/etc/headscale:rw"
        ];

        environments = {
          HEADSCALE_CONFIG = "/etc/headscale/config.yaml";
        };
      };
    };
  };
}
