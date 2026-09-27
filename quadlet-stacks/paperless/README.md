# Paperless Stack

Archives and indexes digital documents

**Official Documentation & Config Instructions**: <https://docs.paperless-ngx.com/>

## Overview

This stack is configured using `hmStacks.paperless` in your host's configurations.
For common configurations (directories, proxy, dashboard integration), see the [template stack README](../template/README.md).

## Example Hub-Side Configuration (`systems/<host>/stacks-vops.nix`)

Add the following code snippet to your machine's configuration to enable and configure the stack:

```nix
hmStacks.paperless = {
  enable = true;
  imageVersion = "x.y.z"; # Replace with desired version tag
  port = "21";
  adminProvisioning = {
    adminPassword = config.sops.secrets."paperless/admin_password".path;
    enable = true;
  };
  dbPassword = config.sops.secrets."paperless/db_password".path;
  ftp = {
    enable = false;
    ftpPassword = config.sops.secrets."paperless/ftp_password".path;
    passivePorts = "40000-40009";
    port = "21";
  };
  imageVersionFtp = "alpine3.23";
  imageVersionPostgres = "alpine3.23";
  imageVersionRedisValkey = "alpine3.23";
  secretKey = config.sops.secrets."paperless/secret_key".path;
  oidc = {
    enable = true;
    clientSecret = config.sops.secrets."paperless/oidc_client_secret".path;
    clientSecretHash = config.sops.secrets."paperless/oidc_client_secret_hash".path;
  };
};
```

## Configuration Options

The following options are specific to this stack (in addition to the common options defined in the template):

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `adminProvisioning.adminPassword` | `path` | `None` | Path to a sensitive file (e.g., API key or cert) to be mounted into the container. |
| `adminProvisioning.adminUser` | `attribute set` | `{ email = "admin@example.com"; userName = "admin"; }` | The administrative user record for initial setup or authentication. |
| `adminProvisioning.enable` | `bool` | `true` | Whether to automatically create an admin user on the first run |
| `dbPassword` | `path` | `None` | Path to a sensitive file (e.g., API key or cert) to be mounted into the container. |
| `ftp.enable` | `bool` | `false` | Whether to enable FTP server. |
| `ftp.ftpPassword` | `path` | `None` | Path to a sensitive file (e.g., API key or cert) to be mounted into the container. |
| `ftp.passivePorts` | `str` | `"40000-40009"` | The FTP passive ports range. |
| `ftp.port` | `str` | `"21"` | The FTP port. |
| `imageVersionFtp` | `str` | `"latest"` | The specific container image tag/version to deploy for ftp server. |
| `imageVersionPostgres` | `str` | `"alpine3.23"` | The specific container image tag/version to deploy for postgres. |
| `imageVersionRedisValkey` | `str` | `"alpine3.23"` | The specific container image tag/version to deploy for redis. |
| `secretKey` | `path` | `None` | Path to a sensitive file (e.g., API key or cert) to be mounted into the container. |

## OIDC SSO Integration

This stack has built-in support for single sign-on (SSO) authentication using Authelia OIDC.
Enable it in your host's configuration under `hmStacks.paperless.oidc.enable = true`.
For options and group definitions, refer to the [OIDC template section](../template/README.md#oidc-configuration).

