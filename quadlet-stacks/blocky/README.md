# Blocky Stack

Proxies DNS requests and blocks ads

**Official Documentation & Config Instructions**: <https://0xerr0r.github.io/blocky/latest/installation/>

## Overview

This stack is configured using `hmStacks.blocky` in your host's configurations.
For common configurations (directories, proxy, dashboard integration), see the [template stack README](../template/README.md).

## Example Hub-Side Configuration (`systems/<host>/stacks-vops.nix`)

Add the following code snippet to your machine's configuration to enable and configure the stack:

```nix
hmStacks.blocky = {
  enable = true;
  imageVersion = "x.y.z"; # Replace with desired version tag
  port = "4000";
  settingsFile = {
      # settings
    };
};
```

## Configuration Options

The following options are specific to this stack (in addition to the common options defined in the template):

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `settingsFile` | `yaml settings` | `None` | Structured configuration settings for Blocky. These values are serialized to YAML and provided to the container. <https://0xerr0r.github.io/blocky/latest/configuration/> |

