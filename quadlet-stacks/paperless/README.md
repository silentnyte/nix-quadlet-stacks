# Paperless Stack

Document Management System

**Official Documentation & Config Instructions**: <https://docs.paperless-ngx.com/>

## Additional Instructions & Links

### Initial Group Setup (Post-Deployment)

On a fresh deployment, Paperless does not create user groups in Django by default.
To allow non-admin SSO users in `paperless_user` to access the UI without a `403 Forbidden` error:

1. Log into Paperless as an administrator (using the local admin credentials or an account in `paperless_admin`).
2. Navigate to: **Manage -> Users & Groups -> Groups -> Add Group**.
3. Set the Name to `paperless_user` (or the value configured in `hmStacks.paperless.oidc.groups.user`).
4. Assign the standard user permissions:
   - `documents`: Can view/add/change/delete document
   - `documents`: Can view/add/change/delete tag, correspondent, document type, storage path
   - `documents`: Can view/add/change/delete saved view & filter rule
   - `documents`: Can view/add/change ui settings (**Required** for the web UI to load)
5. Save the group. Incoming SSO users in `paperless_user` will now automatically sync to this group and inherit its permissions upon login.

## Example Configuration

*File: `systems/<host>/stacks-vops.nix`*

```nix
hmStacks.paperless = {
  enable = true;
  imageVersion = "x.y.z"; # Replace with desired version tag
  port = "21";
  adminProvisioning = {
    adminPassword = config.sops.secrets."paperless/admin_password".path;
    adminUser = {
      displayName = "value";
      email = "admin@example.com";
      userName = "admin";
    };
    enable = true;
  };
  dbPassword = config.sops.secrets."paperless/db_password".path;
  enableTika = false;
  extraEnv = {
      # settings
    };
  ftp = {
    enable = false;
    ftpPassword = config.sops.secrets."paperless/ftp_password".path;
    passivePorts = "40000-40009";
    port = "21";
    publicIP = "127.0.0.1";
  };
  imageVersionFtp = "x.y.z"; # Replace with desired version tag
  imageVersionGotenberg = "x.y.z"; # Replace with desired version tag
  imageVersionPostgres = "x.y.z"; # Replace with desired version tag
  imageVersionRedisValkey = "x.y.z"; # Replace with desired version tag
  imageVersionTika = "x.y.z"; # Replace with desired version tag
  secretKey = config.sops.secrets."paperless/secret_key".path;
  oidc = {
    enable = true;
    clientSecret = config.sops.secrets."paperless/oidc_client_secret".path;
    clientSecretHash = config.sops.secrets."paperless/oidc_client_secret_hash".path;
  };
};
```

## Configuration Options

> Common stack options (storage paths, proxy, metrics) are documented in [ARCHITECTURE.md](../../ARCHITECTURE.md#5-common-stack-options).

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `adminProvisioning.adminPassword` | `path` | `None` | Path to the file containing the admin user password. |
| `adminProvisioning.adminUser` | `submodule` | `{ }` | The administrative user record for initial setup or authentication. |
| `adminProvisioning.adminUser.displayName` | `null or str` | `null` | Optional human-readable display name. |
| `adminProvisioning.adminUser.email` | `str` | `"admin@example.com"` | Email address for account setup, notifications, or TLS certificates. |
| `adminProvisioning.adminUser.userName` | `str` | `"admin"` | Login username. |
| `adminProvisioning.enable` | `bool` | `true` | Whether to automatically create an admin user on the first run. If set to false, an admin user can be manually created using the `createsuperuser` command. See <https://docs.paperless-ngx.com/administration/#create-superuser> |
| `dbPassword` | `path` | `None` | Path to the file containing the database password for Paperless. |
| `enableTika` | `bool` | `false` | Whether to enable Tika and Gotenberg to process Office and e-mail files with OCR. See <https://docs.paperless-ngx.com/configuration/#tika> |
| `extraEnv` | `attrsOf str` | `{ }` | Extra environment variables to set for the Paperless container. See <https://docs.paperless-ngx.com/configuration> |
| `ftp.enable` | `bool` | `false` | Whether to enable FTP server. |
| `ftp.ftpPassword` | `path` | `None` | Path to the file containing the FTP password. |
| `ftp.passivePorts` | `str` | `"40000-40009"` | The FTP passive ports range. |
| `ftp.port` | `str` | `"21"` | The FTP port. |
| `ftp.publicIP` | `null or str` | `"127.0.0.1"` | Public IP address for the FTP server (useful for passive mode NAT traversal). |
| `imageVersionFtp` | `str` | - | The specific container image tag/version to deploy for ftp server. |
| `imageVersionGotenberg` | `str` | - | The specific container image tag/version to deploy for Gotenberg. |
| `imageVersionPostgres` | `str` | - | The specific container image tag/version to deploy for postgres. |
| `imageVersionRedisValkey` | `str` | - | The specific container image tag/version to deploy for redis. |
| `imageVersionTika` | `str` | - | The specific container image tag/version to deploy for Apache Tika. |
| `secretKey` | `path` | `None` | Path to the file containing the Paperless secret key. See <https://docs.paperless-ngx.com/configuration/#PAPERLESS_SECRET_KEY> |

## OIDC SSO Integration

This stack has built-in support for single sign-on (SSO) authentication using Authelia OIDC.
Enable it in your host's configuration under `hmStacks.paperless.oidc.enable = true`.
For options and group definitions, refer to the [ARCHITECTURE.md OIDC section](../../ARCHITECTURE.md#6-oidc-sso-integration).

