# Gatus Stack

Monitors service health and uptime dynamically

**Official Documentation & Config Instructions**: <https://gatus.io/docs>

## Overview

This stack is configured using `hmStacks.gatus` in your host's configurations.
For common configurations (directories, proxy, dashboard integration), see the [template stack README](../template/README.md).

## Example Hub-Side Configuration (`systems/<host>/stacks-vops.nix`)

Add the following code snippet to your machine's configuration to enable and configure the stack:

```nix
hmStacks.gatus = {
  enable = true;
  imageVersion = "x.y.z"; # Replace with desired version tag
  port = "8080";
  settingsFile = {
      # settings
    };
};
```

## Configuration Options

The following options are specific to this stack (in addition to the common options defined in the template):

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `settingsFile` | `yaml settings` | `None` | Structured configuration settings for Gatus. These values are serialized to YAML and provided to the container. <https://gatus.io/docs> |

