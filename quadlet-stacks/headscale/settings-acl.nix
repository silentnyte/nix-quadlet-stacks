_: {
  groups = {
    "group:admin" = ["admin@"];
  };

  tagOwners = {
    "tag:edge" = ["group:admin"];
    "tag:server" = ["group:admin"];
    "tag:backup-target" = ["group:admin"];
  };

  acls = [
    # Edge ingress routes traffic to internal servers over the dedicated mTLS entrypoint
    {
      action = "accept";
      src = ["tag:edge"];
      dst = ["tag:server:8443"];
    }

    # Internal servers can route HTTPS traffic to each other
    {
      action = "accept";
      src = ["tag:server"];
      dst = ["tag:server:443"];
    }

    # Servers and edge can push offsite backups to the backup target
    {
      action = "accept";
      src = ["tag:edge" "tag:server"];
      dst = ["tag:backup-target:22"];
    }

    # Human admins retain unrestricted access across all devices
    {
      action = "accept";
      src = ["group:admin"];
      dst = ["*:*"];
    }
  ];
}
