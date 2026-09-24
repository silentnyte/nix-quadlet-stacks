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
  dbPassword = "value";
  dbType = "postgres";
  giteaPath = "/var/lib/gitea";
  imageVersionPostgres = "alpine3.23";
  internalToken = config.sops.secrets."forgejo/internal_token".path;
  jwtSecret = config.sops.secrets."forgejo/jwt_secret".path;
  lfsJwtSecret = config.sops.secrets."forgejo/lfs_jwt_secret".path;
  password = config.sops.secrets."forgejo/password".path;
  requireSignInView = true;
  secretKey = config.sops.secrets."forgejo/secret_key".path;
  settingsFile = "value";
  sshPort = "2222";
  user = {
    # settings
  };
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
| `dbPassword` | `nullOr path` | `None` | Path to a sensitive file (e.g., API key or cert) to be mounted into the container. |
| `dbType` | `enum ["sqlite" "postgres"]` | `"postgres"` | Type of the database to use. |
| `giteaPath` | `str` | `"/var/lib/gitea"` | Path to gitea directory rootless = /var/lib/gitea standard = /data/gitea |
| `imageVersionPostgres` | `str` | `stackCommon.imageVersionPostgres` | The PostgreSQL container image tag/version. |
| `internalToken` | `path` | `None` | Path to a file containing the internal token. |
| `jwtSecret` | `path` | `None` | Path to a file containing the OAuth2 jwt secret. |
| `lfsJwtSecret` | `path` | `None` | Path to a file containing the LFS JWT secret. |
| `password` | `path` | `None` | Path to a sensitive file (e.g., API key or cert) to be mounted into the container. |
| `requireSignInView` | `bool` | `true` | Whether to require sign-in to view any pages or repositories in Forgejo. |
| `secretKey` | `path` | `None` | Path to a file containing the global secret key. |
| `settingsFile` | `nullOr (either path ini.type)` | `None` | Structured configuration settings for Forgejo. |
| `sshPort` | `str` | `"2222"` | The external SSH port exposed on the host. |
| `user` | `attrs` | `systemInfo.adminUser // {userName = "forgejo-admin"` | The administrative user record for initial setup or authentication. Cannot be `admin` as that username is reserved. |

## OIDC SSO Integration

This stack has built-in support for single sign-on (SSO) authentication using Authelia OIDC.
Enable it in your host's configuration under `hmStacks.forgejo.oidc.enable = true`.
For options and group definitions, refer to the [OIDC template section](../template/README.md#oidc-configuration).

