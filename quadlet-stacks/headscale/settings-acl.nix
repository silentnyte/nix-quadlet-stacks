{systemsConfig, ...}: {
  hosts = {
    vps = systemsConfig.vps.tsIP;
    m1s = systemsConfig.m1s.tsIP;
    nixos-pvevm = systemsConfig.nixos-pveVM.tsIP;
  };

  tagOwners = {
    "tag:edge" = ["admin"];
    "tag:server" = ["admin"];
    "tag:backup-target" = ["admin"];
    "tag:monitoring" = ["admin"];
  };

  acls = [
    # Edge ingress can only route HTTPS traffic to internal application servers
    {
      action = "accept";
      src = ["tag:edge" "vps"];
      dst = ["tag:server:443" "m1s:443" "nixos-pvevm:443"];
    }

    # Servers and edge can push offsite backups to the backup target
    {
      action = "accept";
      src = ["tag:edge" "tag:server" "vps" "m1s"];
      dst = ["tag:backup-target:22" "nixos-pvevm:22"];
    }

    # Servers can ship logs and metrics to the observability stack
    {
      action = "accept";
      src = ["tag:server" "m1s"];
      dst = [
        "tag:monitoring:3100"
        "nixos-pvevm:3100" # Loki
        "tag:monitoring:9090"
        "nixos-pvevm:9090" # Prometheus
      ];
    }

    # Human admins retain unrestricted access across all devices
    {
      action = "accept";
      src = ["group:admin" "admin"];
      dst = ["*:*"];
    }
  ];
}
