# Ntfy Stack

Sends push notifications to mobile and web

**Official Documentation & Config Instructions**: <https://docs.ntfy.sh/>

## Example Configuration

*File: `systems/<host>/stacks-vops.nix`*

```nix
hmStacks.ntfy = {
  enable = true;
  alertUser = "alert_publisher";
  ntfyAlertToken = config.sops.secrets."ntfy/ntfy_alert_token".path;
  ntfyAuthTokens = config.sops.secrets."ntfy/ntfy_auth_tokens".path;
  ntfyAuthUsers = config.sops.secrets."ntfy/ntfy_auth_users".path;
  settings = {
      # settings
    };
};
```

## Configuration Options

> Common stack options (storage paths, proxy, metrics) are documented in [ARCHITECTURE.md](../../ARCHITECTURE.md#5-common-stack-options).

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `alertUser` | `str` | `"alert_publisher"` | Username granted write-only access to `alerts*` topics in `NTFY_AUTH_ACCESS`. |
| `ntfyAlertToken` | `path` | `None` | Path to the ntfy alert token secret file (NTFY_ALERT_TOKEN). |
| `ntfyAuthTokens` | `path` | `None` | Path to the ntfy auth tokens secret file (NTFY_AUTH_TOKENS). |
| `ntfyAuthUsers` | `path` | `None` | Path to the ntfy auth users secret file (NTFY_AUTH_USERS). |
| `settings` | `path or YAML 1.1 value` | `{ }` | Structured configuration settings for Ntfy. Serialized to YAML and mounted via `stack-files`. Override with a custom path to supply an external file. The final configuration file will be templated with `gomplate`, so secrets can be read from files or environment variables. - <https://docs.ntfy.sh/config/#config-options> - <https://docs.ntfy.sh/config/#configuring-the-ntfy-server> - <https://github.com/binwiederhier/ntfy/blob/main/server/server.yml> |

