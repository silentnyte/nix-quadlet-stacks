# Forgejo Stack

Git Server

**Official Documentation & Config Instructions**: <https://forgejo.org/docs/latest/>

## Overview

This stack is configured using `hmStacks.forgejo` in your host's configurations.
For common configurations (directories, proxy, dashboard integration), see the [template stack README](../template/README.md).

## Example Hub-Side Configuration (`systems/<host>/stacks-vops.nix`)

Add the following code snippet to your machine's configuration to enable and configure the stack:

```nix
hmStacks.forgejo = {
  enable = true;
  imageVersion = "x.y.z"; # Replace with desired version tag
  adminProvisioning = {
    enable = true;
    password = config.sops.secrets."forgejo/admin_password".path;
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
  settingsFile = {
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

The following options are specific to this stack (in addition to the common options defined in the template):

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `adminProvisioning.enable` | `bool` | `true` | Whether to automatically create an admin user on the first run. |
| `adminProvisioning.password` | `path` | `None` | Path to a sensitive file (e.g., API key or cert) to be mounted into the container. |
| `adminProvisioning.user` | `attribute set` | `{ email = "admin@example.com"; userName = "forgejo-admin"; }` | The administrative user record for initial setup or authentication. Cannot be `admin` as that username is reserved. |
| `dbPassword` | `null or path` | `None` | Path to a sensitive file (e.g., API key or cert) to be mounted into the container. |
| `dbType` | `one of "sqlite", "postgres"` | `"postgres"` | Type of the database to use. |
| `giteaPath` | `str` | `"/var/lib/gitea"` | Path to gitea directory rootless = /var/lib/gitea standard = /data/gitea |
| `imageVersionPostgres` | `str` | - | The PostgreSQL container image tag/version. |
| `internalToken` | `path` | `None` | Path to a file containing the internal token. |
| `jwtSecret` | `path` | `None` | Path to a file containing the OAuth2 jwt secret. |
| `lfsJwtSecret` | `path` | `None` | Path to a file containing the LFS JWT secret. |
| `requireSignInView` | `bool` | `true` | Whether to require sign-in to view any pages or repositories in Forgejo. |
| `secretKey` | `path` | `None` | Path to a file containing the global secret key. |
| `settingsFile` | `null or path or attrsOf section of an INI file (attrs of INI atom (null, bool, int, float or str))` | `None` | Structured configuration settings for Forgejo. |
| `sshPort` | `str` | `"2222"` | The external SSH port exposed on the host. |

## OIDC SSO Integration

This stack has built-in support for single sign-on (SSO) authentication using Authelia OIDC.
Enable it in your host's configuration under `hmStacks.forgejo.oidc.enable = true`.
For options and group definitions, refer to the [OIDC template section](../template/README.md#oidc-configuration).

