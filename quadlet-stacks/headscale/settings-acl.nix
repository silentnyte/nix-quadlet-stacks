{...}: {
  groups = {
    "group:admin" = ["admin@" "vops@"];
  };

  tagOwners = {
    "tag:edge" = ["group:admin"];
    "tag:server" = ["group:admin"];
    "tag:backup-target" = ["group:admin"];
    "tag:monitoring" = ["group:admin"];
  };

  acls = [
    # Edge ingress can only route HTTPS traffic to internal application servers
    {
      action = "accept";
      src = ["tag:edge"];
      dst = ["tag:server:443"];
    }

    # Servers and edge can push offsite backups to the backup target
    {
      action = "accept";
      src = ["tag:edge" "tag:server"];
      dst = ["tag:backup-target:22"];
    }

    # Servers can ship logs and metrics to the observability stack
    {
      action = "accept";
      src = ["tag:edge" "tag:server"];
      dst = [
        "tag:monitoring:3100" # Loki
        "tag:monitoring:9090" # Prometheus
      ];
    }

    # Human admins retain unrestricted access across all devices
    {
      action = "accept";
      src = ["group:admin" "autogroup:member"];
      dst = ["*:*"];
    }
  ];
}
