# Pangolin Stack

Secure identity-based remote access powered by WireGuard

**Official Documentation & Config Instructions**: <https://docs.pangolin.net/>

## Additional Instructions & Links

### Initial Setup
To complete initial setup, navigate to: <https://pangolin.example.com/auth/initial-setup>

**Advanced Configuration Reference**: <https://docs.pangolin.net/self-host/advanced/config-file>

### OIDC Configuration
Configure the OIDC Identity Provider in the Pangolin Admin UI Dashboard
#### Server Admin -> Identity Providers -> OAuth2/OIDC

- **Client ID**: `<stack-name>` (e.g. `pangolin`)
- **Client Secret**: Raw secret value from your sops secret file
- **Authorization URL**: `https://auth.<domain>/api/oidc/authorization`
- **Token URL**: `https://auth.<domain>/api/oidc/token`
- **Scopes**: `openid profile email groups`

#### Auto Provision Settings > Organization Policy > Raw Expression
  ```text
  [contains(groups || `[]`, 'pangolin_admin') && ['Admin'] || contains(groups || `[]`, 'pangolin_users') && ['Member'] || ['Member']][]
  ```

### Suggested App Routing Through Pangolin

#### Truly Public Resources (No Pangolin Auth)
- **Authelia**: Required if you have enabled OIDC for Pangolin
- **ntfy**: Ensure you configure auth tokens/passwords for topics
- **immich**: Required to allow remote background synchronization for mobile clients

#### Pangolin-Protected Resources (Pangolin SSO / 2FA Gate)
- Any web application accessed primarily through a desktop/mobile browser

## Overview

This stack is configured using `hmStacks.pangolin` in your host's configurations.
For common configurations (directories, proxy, dashboard integration), see the [template stack README](../template/README.md).

## Example Hub-Side Configuration (`systems/<host>/stacks-vops.nix`)

Add the following code snippet to your machine's configuration to enable and configure the stack:

```nix
hmStacks.pangolin = {
  enable = true;
  imageVersion = "x.y.z"; # Replace with desired version tag
  addHosts = [ ];
  dashboardUrl = "https://pangolin.example.com";
  dbConnection = "value";
  dbPassword = config.sops.secrets."pangolin/db_password".path;
  domains = {
    "entry-name" = {
      baseDomain = "value";
      certResolver = "letsencrypt";
      preferWildcardCert = true;
    };
  };
  gerbilBaseEndpoint = "pangolin.example.com";
  imageVersionGerbil = "x.y.z"; # Replace with desired version tag
  imageVersionPostgres = "x.y.z"; # Replace with desired version tag
  pangolinBadger = {
    pluginVersion = "x.y.z"; # Replace with desired version tag
  };
  serverSecret = "value";
  settingsFile = {
      # settings
    };
  oidc = {
    enable = true;
    clientSecret = config.sops.secrets."pangolin/oidc_client_secret".path;
    clientSecretHash = config.sops.secrets."pangolin/oidc_client_secret_hash".path;
  };
};
```

## Configuration Options

The following options are specific to this stack (in addition to the common options defined in the template):

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `addHosts` | `listOf str` | `[ "auth.example.com:127.0.0.1" ]` | List of additional hosts to add to the Pangolin pod /etc/hosts. |
| `dashboardUrl` | `str` | `"https://pangolin.example.com"` | The public dashboard URL for Pangolin (e.g., https://pangolin.example.com). |
| `dbConnection` | `str` | `None` | The database connection string. |
| `dbPassword` | `path` | `None` | Path to a sensitive file (e.g., API key or cert) to be mounted into the container. |
| `domains` | `listOf submodule` | `[ ]` | List of domains to configure for Pangolin. |
| `domains.*.baseDomain` | `str` | `None` | The base domain for this domain entry. |
| `domains.*.certResolver` | `str` | `"letsencrypt"` | The certificate resolver to use. |
| `domains.*.preferWildcardCert` | `bool` | `true` | Whether to prefer wildcard certificates. |
| `gerbilBaseEndpoint` | `str` | `"pangolin.example.com"` | The base endpoint URL for Gerbil (e.g., pangolin.example.com). |
| `imageVersionGerbil` | `str` | - | The specific container image tag/version to deploy for gerbil. |
| `imageVersionPostgres` | `str` | - | The specific container image tag/version to deploy for database. |
| `pangolinBadger.pluginVersion` | `str` | - | The specific Traefik badger plugin version to deploy. |
| `serverSecret` | `str` | `None` | The server secret for Pangolin. |
| `settingsFile` | `YAML 1.1 value` | `None` | Structured configuration settings for Pangolin. These values are serialized to YAML and provided to the container. <https://docs.pangolin.net/self-host/advanced/config-file> |

## OIDC SSO Integration

This stack has built-in support for single sign-on (SSO) authentication using Authelia OIDC.
Enable it in your host's configuration under `hmStacks.pangolin.oidc.enable = true`.
For options and group definitions, refer to the [OIDC template section](../template/README.md#oidc-configuration).

