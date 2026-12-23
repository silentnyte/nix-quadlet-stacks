{
  cfg,
  appCfg,
  systemInfo ? null,
  stackCommon ? null,
  lib ? null,
  ...
}:
{
  server_url = appCfg.meta.externalUrl;
  listen_addr = "0.0.0.0:${appCfg.meta.port}";
  metrics_listen_addr = "0.0.0.0:9090";
  grpc_listen_addr = "0.0.0.0:50443";
  grpc_allow_insecure = false;
  noise = {
    private_key_path = "/var/lib/headscale/noise_private.key";
  };
  prefixes = {
    v4 = "100.64.0.0/10";
    v6 = "fd7a:115c:a1e0::/48";
  };
  derp = {
    server =
      {
        enabled = true;
        region_id = 999;
        region_code = "headscale";
        region_name = "Headscale Embedded DERP";
        stun_listen_addr = "0.0.0.0:${toString cfg.stunPort}";
        private_key_path = "/var/lib/headscale/derp_server_private.key";
        automatically_add_embedded_derp_region = true;
        # Tailscale sentinel disables IPv6 netcheck probing for region 999
        ipv6 = "none";
      }
      // lib.optionalAttrs (systemInfo != null && (systemInfo.hostIP or null) != null && systemInfo.hostIP != "") {
        # Skip client DNS lookups for region 999 to prevent netcheck probe-cancellation races
        ipv4 = systemInfo.hostIP;
      };
    urls = [
      "https://controlplane.tailscale.com/derpmap/default"
    ];
    auto_update_enabled = true;
    update_frequency = "24h";
  };
  disable_check_updates = true;
  node = {
    ephemeral = {
      inactivity_timeout = "30m";
    };
  };
  database = {
    type = "sqlite";
    sqlite = {
      path = "/var/lib/headscale/db.sqlite";
    };
  };
  dns =
    {
      magic_dns = true;
      base_domain = cfg.baseDomain;
      # Keep each node's own resolvers (blocky on m1s/nixvm, public DNS on the VPS).
      # MagicDNS then only answers the tailnet base domain (split DNS) instead of
      # becoming the `~.` default route for every query.
      override_local_dns = false;
      nameservers =
        {
          global = [];
        }
        // lib.optionalAttrs (cfg ? dns && cfg.dns.splitNameservers != {}) {
          split = cfg.dns.splitNameservers;
        };
    }
    // lib.optionalAttrs (cfg ? dns && cfg.dns.extraRecords != []) {
      extra_records = cfg.dns.extraRecords;
    };
}
// lib.optionalAttrs (cfg ? oidc && cfg.oidc.enable) {
  oidc =
    {
      only_start_if_oidc_is_available = cfg.oidc.onlyStartIfOidcIsAvailable;
      issuer = stackCommon.authUrl;
      client_id = "headscale";
      client_secret_path = "/run/secrets/headscale_oidc_client_secret";
      scope = ["openid" "profile" "email"] ++ lib.optional (cfg.oidc.groups.user != null) "groups";
      pkce = {
        enabled = true;
        method = "S256";
      };
    }
    // lib.optionalAttrs (cfg.oidc.groups.user != null) {
      allowed_groups = [cfg.oidc.groups.user];
    };
}
// lib.optionalAttrs (cfg ? acl && cfg.acl.enable) {
  policy = {
    mode = "file";
    path = "/etc/headscale/acl.json";
  };
}
