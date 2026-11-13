# Test Stack Stack

Provides a testing environment for stacks

**Official Documentation & Config Instructions**: <https://github.com/SEIAROTg/quadlet-nix>

## Example Configuration

*File: `systems/<host>/stacks-vops.nix`*

```nix
hmStacks.test = {
  enable = true;
  imageVersion = "x.y.z"; # Replace with desired version tag
  dbPassword = config.sops.secrets."test/db_password".path;
  secretEnv = config.sops.secrets."test/secret_env".path;
  settingsFile = {
      # settings
    };
};
```

## Configuration Options

> Common stack options (storage paths, proxy, metrics) are documented in [ARCHITECTURE.md](../../ARCHITECTURE.md#5-common-stack-options).

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `dbPassword` | `path` | `None` | Path to the sops-managed database password secret file. |
| `secretEnv` | `path` | `None` | Path to the sops-managed environment secret file. |
| `settingsFile` | `YAML 1.1 value` | `null` | Structured configuration settings for Test Stack. These values are serialized to YAML and provided to the container. <https://docs.pangolin.net/self-host/advanced/config-file> |

