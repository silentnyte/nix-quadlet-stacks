# Jellyfin Stack

Media Server

> [!IMPORTANT]
> Always restart the container after enabling a new plugin.

**Official Documentation & Config Instructions**: <https://docs.linuxserver.io/images/docker-jellyfin/>

## Additional Instructions & Links

### OIDC Configuration
Authelia Client Documentation: <https://www.authelia.com/integration/openid-connect/clients/jellyfin/>

To enable SSO in the Jellyfin Web UI, install the SSO plugin using this repository manifest:
- **jellyfin-plugin-sso**: [manifest](https://raw.githubusercontent.com/9p4/jellyfin-plugin-sso/manifest-release/manifest.json)
  - Repository: [9p4/jellyfin-plugin-sso](https://github.com/9p4/jellyfin-plugin-sso)

### Plugin Management

You can install plugins using these resources:
- **awesome-jellyfin**: [awesome-jellyfin/awesome-jellyfin](https://github.com/awesome-jellyfin/awesome-jellyfin)
- **jyourstone**: [manifest](https://raw.githubusercontent.com/jyourstone/jellyfin-plugin-manifest/main/manifest.json)
  - [jyourstone/jellyfin-smartlists-plugin](https://github.com/jyourstone/jellyfin-smartlists-plugin)
- **iamparadox**: [manifest](https://www.iamparadox.dev/jellyfin/plugins/manifest.json)
  - [IAmParadox27/jellyfin-plugin-file-transformation](https://github.com/IAmParadox27/jellyfin-plugin-file-transformation)
  - [IAmParadox27/jellyfin-plugin-pages](https://github.com/IAmParadox27/jellyfin-plugin-pages)

### Database Optimization

The built-in **Optimize database** scheduled task runs every 6 hours by default and
executes `VACUUM` on the full `jellyfin.db`. To reduce disk write churn, change its
schedule to daily or weekly in **Dashboard -> Scheduled Tasks -> Optimize database**,
or update it via Jellyfin's REST API (`POST /ScheduledTasks/{taskId}/Triggers`) using
an API key after startup.

## Example Configuration

*File: `systems/<host>/stacks-vops.nix`*

```nix
hmStacks.jellyfin = {
  enable = true;
  oidc = {
    enable = true;
    clientSecret = config.sops.secrets."jellyfin/oidc_client_secret".path;
    clientSecretHash = config.sops.secrets."jellyfin/oidc_client_secret_hash".path;
  };
};
```

## Configuration Options

> Common stack options (storage paths, proxy, metrics) are documented in [ARCHITECTURE.md](../../ARCHITECTURE.md#5-common-stack-options).

## OIDC SSO Integration

This stack has built-in support for single sign-on (SSO) authentication using Authelia OIDC.
Enable it in your host's configuration under `hmStacks.jellyfin.oidc.enable = true`.
For options and group definitions, refer to the [ARCHITECTURE.md OIDC section](../../ARCHITECTURE.md#6-oidc-sso-integration).

