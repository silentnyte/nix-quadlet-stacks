# ==============================================================================
# BACKUP-EXT CONTRACT
# ------------------------------------------------------------------------------
# Input:  virtualisation.quadlet.containers.<name>.backup-ext
#         - type: "postgres" | "sqlite" | null
#         - user: database user for pg_dumpall (defaults to "postgres")
#         - paths: host path(s) / globs for SQLite database files
# Output: Declarative database backup metadata scraped by hub `getBackupDatabases`
#         into host `services.borgbackup.jobs` via `myLib.mkDatabaseDumpHooks`.
# ==============================================================================
{lib, ...}:
with lib; let
  backupContainerOptions = {config, ...}: {
    options.backup-ext = {
      enable = mkOption {
        type = types.bool;
        default = config.backup-ext.type != null;
        description = "Whether to include this container in automated database dumps.";
      };

      type = mkOption {
        type = types.nullOr (types.enum ["postgres" "sqlite"]);
        default = null;
        description = "Database engine type for consistent backup.";
      };

      user = mkOption {
        type = types.str;
        default = config.containerConfig.environments.POSTGRES_USER or "postgres";
        description = "Database user for postgres dumps via pg_dumpall (defaults to container's POSTGRES_USER or postgres).";
      };

      paths = mkOption {
        type = types.coercedTo types.str (p: [p]) (types.listOf types.str);
        default = [];
        description = "Host file path(s) or globs for SQLite databases.";
      };
    };
  };
in {
  options.virtualisation.quadlet.containers = mkOption {
    type = types.attrsOf (types.submodule backupContainerOptions);
  };
}
