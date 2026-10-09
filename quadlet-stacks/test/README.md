# Test Stack Stack

Provides a testing environment for stacks

**Official Documentation & Config Instructions**: <https://github.com/SEIAROTg/quadlet-nix>

## Overview

This stack is configured using `hmStacks.test` in your host's configurations.
For common configurations (directories, proxy, dashboard integration), see the [template stack README](../template/README.md).

## Example Hub-Side Configuration (`systems/<host>/stacks-vops.nix`)

Add the following code snippet to your machine's configuration to enable and configure the stack:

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

The following options are specific to this stack (in addition to the common options defined in the template):

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `dbPassword` | `path` | `None` | Path to the sops-managed database password secret file. |
| `secretEnv` | `path` | `None` | Path to the sops-managed environment secret file. |
| `settingsFile` | `YAML 1.1 value` | `None` | Structured configuration settings for Test Stack. These values are serialized to YAML and provided to the container. <https://docs.pangolin.net/self-host/advanced/config-file> |

