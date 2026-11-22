{cfg}: {
  groups =
    {
      "group:admin" = ["admin@"];
    }
    // (cfg.acl.extraGroups or {});

  tagOwners =
    {
      # Restrict all infrastructure tag ownership to human admins (never tag:edge)
      "tag:edge" = ["group:admin"];
      "tag:server" = ["group:admin"];
      "tag:backup-target" = ["group:admin"];
    }
    // (cfg.acl.extraTagOwners or {});

  acls =
    [
      # Edge ingress forwards public HTTPS and telemetry (Loki/Prometheus) strictly over TCP mTLS (:8443)
      {
        action = "accept";
        proto = "tcp";
        src = ["tag:edge"];
        dst = ["tag:server:8443"];
      }

      # Edge node pushes append-only BorgBackup archives to backup target over TCP SSH (:22)
      {
        action = "accept";
        proto = "tcp";
        src = ["tag:edge"];
        dst = ["tag:backup-target:22"];
      }

      # Human admins (e.g. wsl) retain full access across all tailnet devices for deployments and maintenance
      {
        action = "accept";
        src = ["group:admin"];
        dst = ["*:*"];
      }
    ]
    ++ (cfg.acl.extraRules or []);
}
