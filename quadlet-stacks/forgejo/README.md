# Forgejo Stack

Git Server

**Official Documentation & Config Instructions**: <https://forgejo.org/docs/latest/>

## Example Configuration

*File: `systems/<host>/stacks-vops.nix`*

```nix
hmStacks.forgejo = {
  enable = true;
  imageVersion = "x.y.z"; # Replace with desired version tag
  actionsSecrets = {
    apiToken = config.sops.secrets."forgejo/api_token".path;
    orgs = {
        # settings
      };
    repos = {
        # settings
      };
    user = {
        # settings
      };
  };
  adminProvisioning = {
    adminPassword = config.sops.secrets."forgejo/admin_password".path;
    adminUser = {
      displayName = "value";
      email = "admin@example.com";
      userName = "forgejo-admin";
    };
    enable = true;
  };
  dbPassword = config.sops.secrets."forgejo/db_password".path;
  dbType = "postgres";
  giteaPath = "/var/lib/gitea";
  imageVersionPostgres = "x.y.z"; # Replace with desired version tag
  internalToken = config.sops.secrets."forgejo/internal_token".path;
  jwtSecret = config.sops.secrets."forgejo/jwt_secret".path;
  lfsJwtSecret = config.sops.secrets."forgejo/lfs_jwt_secret".path;
  requireSignInView = true;
  secretKey = config.sops.secrets."forgejo/secret_key".path;
  settings = {
      # settings
    };
  sshPort = "2222";
  oidc = {
    enable = true;
    clientSecret = config.sops.secrets."forgejo/oidc_client_secret".path;
    clientSecretHash = config.sops.secrets."forgejo/oidc_client_secret_hash".path;
  };
};
```

## Configuration Options

> Common stack options (storage paths, proxy, metrics) are documented in [ARCHITECTURE.md](../../ARCHITECTURE.md#5-common-stack-options).

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `actionsSecrets.apiToken` | `null or path` | `null` | Path to a sops-managed Forgejo PAT (`write:organization`, `write:repository`, and/or `write:user`) used to declaratively upsert Actions secrets via the local API on startup. |
| `actionsSecrets.orgs` | `attrsOf attrsOf path` | `{ }` | Organization-scoped Actions secrets keyed by organization name, then secret name to secret file path. |
| `actionsSecrets.repos` | `attrsOf attrsOf path` | `{ }` | Repository-scoped Actions secrets keyed by `owner/repo`, then secret name to secret file path. |
| `actionsSecrets.user` | `attrsOf path` | `{ }` | User-scoped Actions secrets for the `apiToken` owner, mapping secret names to secret file paths. |
| `adminProvisioning.adminPassword` | `path` | `None` | Path to the file containing the admin user password. |
| `adminProvisioning.adminUser` | `submodule` | `{ }` | The administrative user record for initial setup or authentication. Cannot be `admin` as that username is reserved. |
| `adminProvisioning.adminUser.displayName` | `null or str` | `null` | Optional human-readable display name. |
| `adminProvisioning.adminUser.email` | `str` | `"admin@example.com"` | Email address for account setup, notifications, or TLS certificates. |
| `adminProvisioning.adminUser.userName` | `str` | `"forgejo-admin"` | Login username. |
| `adminProvisioning.enable` | `bool` | `true` | Whether to automatically create an admin user on the first run. |
| `dbPassword` | `null or path` | `null` | Path to a sensitive file (e.g., API key or cert) to be mounted into the container. |
| `dbType` | `one of "sqlite", "postgres"` | `"postgres"` | Type of the database to use. |
| `giteaPath` | `str` | `"/var/lib/gitea"` | Path to gitea directory rootless = /var/lib/gitea standard = /data/gitea |
| `imageVersionPostgres` | `str` | - | The PostgreSQL container image tag/version. |
| `internalToken` | `path` | `None` | Path to a file containing the internal token. |
| `jwtSecret` | `path` | `None` | Path to a file containing the OAuth2 jwt secret. |
| `lfsJwtSecret` | `path` | `None` | Path to a file containing the LFS JWT secret. |
| `requireSignInView` | `bool` | `true` | Whether to require sign-in to view any pages or repositories in Forgejo. |
| `secretKey` | `path` | `None` | Path to a file containing the global secret key. |
| `settings` | `null or path or attrsOf section of an INI file (attrs of INI atom (null, bool, int, float or str))` | `null` | Structured configuration settings for Forgejo. Serialized to INI and mounted via `stack-files`. Override with a custom path to supply an external file. <https://forgejo.org/docs/latest/admin/config-cheat-sheet/> |
| `sshPort` | `str` | `"2222"` | The external SSH port exposed on the host. |

## OIDC SSO Integration

This stack has built-in support for single sign-on (SSO) authentication using Authelia OIDC.
Enable it in your host's configuration under `hmStacks.forgejo.oidc.enable = true`.
For options and group definitions, refer to the [ARCHITECTURE.md OIDC section](../../ARCHITECTURE.md#6-oidc-sso-integration).

