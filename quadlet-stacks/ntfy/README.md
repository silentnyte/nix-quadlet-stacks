# Ntfy Stack

Sends push notifications to mobile and web

**Official Documentation & Config Instructions**: <https://docs.ntfy.sh/>

## Example Configuration

*File: `systems/<host>/stacks-vops.nix`*

```nix
hmStacks.ntfy = {
  enable = true;
  imageVersion = "x.y.z"; # Replace with desired version tag
  ntfyAdminToken = config.sops.secrets."ntfy/ntfy_admin_token".path;
  ntfyAlertToken = config.sops.secrets."ntfy/ntfy_alert_token".path;
  ntfyAuthTokens = config.sops.secrets."ntfy/ntfy_auth_tokens".path;
  ntfyAuthUsers = config.sops.secrets."ntfy/ntfy_auth_users".path;
  settingsFile = {
      # settings
    };
};
```

## Configuration Options

> Common stack options (storage paths, proxy, metrics) are documented in the [template stack README](../template/README.md).

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `ntfyAdminToken` | `path` | `None` | Path to the ntfy admin token secret file (NTFY_ADMIN_TOKEN). |
| `ntfyAlertToken` | `path` | `None` | Path to the ntfy alert token secret file (NTFY_ALERT_TOKEN). |
| `ntfyAuthTokens` | `path` | `None` | Path to the ntfy auth tokens secret file (NTFY_AUTH_TOKENS). |
| `ntfyAuthUsers` | `path` | `None` | Path to the ntfy auth users secret file (NTFY_AUTH_USERS). |
| `settingsFile` | `YAML 1.1 value` | `{ }` | Structured configuration settings for Ntfy. These values are serialized to YAML and provided to the container. The final configuration file will be templated with `gomplate`, so secrets can be read from files or environment variables. - <https://docs.ntfy.sh/config/#config-options> - <https://docs.ntfy.sh/config/#configuring-the-ntfy-server> - <https://github.com/binwiederhier/ntfy/blob/main/server/server.yml> |

