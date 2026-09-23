# Loki Stack

Aggregates and queries system application logs

**Official Documentation & Config Instructions**: <https://grafana.com/docs/loki/latest/>

## Overview

This stack is configured using `hmStacks.loki` in your host's configurations.
For common configurations (directories, proxy, dashboard integration), see the [template stack README](../template/README.md).

## Example Hub-Side Configuration (`systems/<host>/stacks-vops.nix`)

Add the following code snippet to your machine's configuration to enable and configure the stack:

```nix
hmStacks.loki = {
  enable = true;
  imageVersion = "x.y.z"; # Replace with desired version tag
  port = "3100";
  settingsFile = {
      # settings
    };
};
```

## Configuration Options

The following options are specific to this stack (in addition to the common options defined in the template):

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `settingsFile` | `yaml settings` | `None` | Structured configuration settings for Loki. These values are serialized to YAML and provided to the container. <https://grafana.com/docs/loki/latest/configure/> |

