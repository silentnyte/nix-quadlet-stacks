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

## Overview

This stack is configured using `hmStacks.syncstorage-rs` in your host's configurations.
For common configurations (directories, proxy, dashboard integration), see the [template stack README](../template/README.md).

## Example Hub-Side Configuration (`systems/<host>/stacks-vops.nix`)

Add the following code snippet to your machine's configuration to enable and configure the stack:

```nix
hmStacks.syncstorage-rs = {
  enable = true;
  imageVersion = "x.y.z"; # Replace with desired version tag
  databaseUrl = config.sops.secrets."syncstorage-rs/database_url".path;
  dbPassword = config.sops.secrets."syncstorage-rs/db_password".path;
  fxaEmailDomain = "api.accounts.firefox.com";
  fxaOAuthServerUrl = "https://oauth.accounts.firefox.com";
  humanLogs = false;
  imageVersionPostgres = "x.y.z"; # Replace with desired version tag
  initNodeUrl = "https://fxsync.example.com";
  logLevel = "warn";
  masterSecret = config.sops.secrets."syncstorage-rs/master_secret".path;
  settingsFile = {
      # settings
    };
  tokenserverDatabaseUrl = config.sops.secrets."syncstorage-rs/tokenserver_database_url".path;
};
```

## Configuration Options

The following options are specific to this stack (in addition to the common options defined in the template):

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `databaseUrl` | `path` | `None` | Path to the sops-managed secret (or sops template) containing the database connection URL (e.g., postgres://syncstorage-rs_db_user:<password>@127.0.0.1:5432/syncstorage-rs). |
| `dbPassword` | `null or path` | `null` | Path to the sops-managed secret file containing the database password for the built-in PostgreSQL container. |
| `fxaEmailDomain` | `str` | `"api.accounts.firefox.com"` | The Firefox Accounts email domain for token validation. |
| `fxaOAuthServerUrl` | `str` | `"https://oauth.accounts.firefox.com"` | The Firefox Accounts OAuth server URL. |
| `humanLogs` | `bool` | `false` | Whether to emit human-readable logs instead of JSON. |
| `imageVersionPostgres` | `str` | - | The PostgreSQL container image tag/version. |
| `initNodeUrl` | `str` | `"https://fxsync.example.com"` | The public storage node URL where clients will access the sync server. |
| `logLevel` | `str` | `"warn"` | Rust log level (e.g., info, debug, warn). |
| `masterSecret` | `path` | `None` | Path to the sops-managed secret file containing the master secret used for cryptographic operations. |
| `settingsFile` | `null or TOML value` | `null` | Optional structured TOML configuration settings for syncstorage-rs. If provided, the file will be generated and copied to configDir via stack-files. |
| `tokenserverDatabaseUrl` | `path` | `"<dummy-secret>"` | Path to the sops-managed secret file containing the tokenserver database URL. Defaults to databaseUrl. |

