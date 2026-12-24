# Forgejo Runner Stack

Actions runner for Forgejo

**Official Documentation & Config Instructions**: <https://forgejo.org/docs/latest/admin/actions/>

## Example Configuration

*File: `systems/<host>/stacks-vops.nix`*

```nix
hmStacks.forgejo-runner = {
  enable = true;
  imageVersion = "x.y.z"; # Replace with desired version tag
  instanceUrl = "https://git.example.com";
  settings = {
      # settings
    };
  token = config.sops.secrets."forgejo-runner/token".path;
  uuid = config.sops.secrets."forgejo-runner/uuid".path;
};
```

## Configuration Options

> Common stack options (storage paths, proxy, metrics) are documented in [ARCHITECTURE.md](../../ARCHITECTURE.md#5-common-stack-options).

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `instanceUrl` | `null or str` | `"https://git.example.com"` | URL of the Forgejo instance for the primary connection. Defaults to the local `forgejo` stack external URL when enabled. |
| `settings` | `path or YAML 1.1 value` | `{ }` | Structured configuration settings for Forgejo Runner. Serialized to YAML and rendered at startup via `gomplate` to `/run/user/1000/forgejo-runner/config.yaml`. Override with a custom path to supply an external file. <https://code.forgejo.org/forgejo/runner/src/branch/main/internal/pkg/config/config.example.yaml> |
| `token` | `null or path` | `null` | Path to the sops-managed runner token secret file for the primary connection, mounted via `stack-secrets` and loaded through `token_url`. |
| `uuid` | `null or path` | `null` | Path to the sops-managed runner UUID secret file for the primary connection, rendered into the runtime `config.yaml` via `gomplate` (upstream lacks `uuid_url`). Pair with `token`, or omit both when defining `settings.server.connections` manually. |

