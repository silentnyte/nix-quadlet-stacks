# Podman Exporter Stack

Exports Podman container metrics

**Official Documentation & Config Instructions**: <https://github.com/containers/prometheus-podman-exporter#prometheus-podman-exporter>

## Overview

This stack is configured using `hmStacks.podman-exporter` in your host's configurations.
For common configurations (directories, proxy, dashboard integration), see the [template stack README](../template/README.md).

## Example Hub-Side Configuration (`systems/<host>/stacks-vops.nix`)

Add the following code snippet to your machine's configuration to enable and configure the stack:

```nix
hmStacks.podman-exporter = {
  enable = true;
  imageVersion = "x.y.z"; # Replace with desired version tag
  metricsPort = "9882";
};
```

## Configuration Options

The following options are specific to this stack (in addition to the common options defined in the template):

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `metricsPort` | `str` | `"9882"` | The internal container port for metrics endpoint. |

