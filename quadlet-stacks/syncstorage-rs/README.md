# Firefox Sync Stack

Mozilla Firefox Syncstorage & Tokenserver (syncstorage-rs)

**Official Documentation & Config Instructions**: <https://mozilla-services.github.io/syncstorage-rs/>

## Additional Instructions & Links

### Enable Sync in Firefox:
- Go to about:config in Firefox
- Find the identity.sync.tokenserver.uri configuration
- Change the value to https://<appCfg.meta.externalUrl>/1.0/sync/1.5
- Restart Firefox
- Go to about:preferences#sync
- Create Mozilla account and login

## Example Configuration

*File: `systems/<host>/stacks-vops.nix`*

```nix
hmStacks.syncstorage-rs = {
  enable = true;
  imageVersion = "x.y.z"; # Replace with desired version tag
  databaseUrl = config.sops.secrets."syncstorage-rs/database_url".path;
  dbPassword = config.sops.secrets."syncstorage-rs/db_password".path;
  extraEnv = {
      # settings
    };
  imageVersionPostgres = "x.y.z"; # Replace with desired version tag
  masterSecret = config.sops.secrets."syncstorage-rs/master_secret".path;
  settings = {
      # settings
    };
  tokenserverDatabaseUrl = config.sops.secrets."syncstorage-rs/tokenserver_database_url".path;
};
```

## Configuration Options

> Common stack options (storage paths, proxy, metrics) are documented in [ARCHITECTURE.md](../../ARCHITECTURE.md#5-common-stack-options).

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `databaseUrl` | `path` | `None` | Path to the sops-managed secret (or sops template) containing the database connection URL (e.g., postgres://syncstorage-rs_db_user:<password>@127.0.0.1:5432/syncstorage-rs). |
| `dbPassword` | `null or path` | `null` | Path to the sops-managed secret file containing the database password for the built-in PostgreSQL container. |
| `extraEnv` | `attrsOf str` | `{ }` | Extra environment variables passed to the container. |
| `imageVersionPostgres` | `str` | - | The PostgreSQL container image tag/version. |
| `masterSecret` | `path` | `None` | Path to the sops-managed secret file containing the master secret used for cryptographic operations. |
| `settings` | `null or path or TOML value` | `null` | Optional structured TOML configuration settings for syncstorage-rs. If provided, the file will be serialized and copied to configDir via `stack-files`. Override with a custom path to supply an external file. |
| `tokenserverDatabaseUrl` | `path` | `"<dummy-secret>"` | Path to the sops-managed secret file containing the tokenserver database URL. Defaults to databaseUrl. |

