# Alertmanager Stack

Handles and routes alerts

**Official Documentation & Config Instructions**: <https://prometheus.io/docs/prometheus/latest/getting_started/>

## Overview

This stack is configured using `hmStacks.alertmanager` in your host's configurations.
For common configurations (directories, proxy, dashboard integration), see the [template stack README](../template/README.md).

## Example Hub-Side Configuration (`systems/<host>/stacks-vops.nix`)

Add the following code snippet to your machine's configuration to enable and configure the stack:

```nix
hmStacks.alertmanager = {
  enable = true;
  imageVersion = "x.y.z"; # Replace with desired version tag
  port = "9093";
  settingsFile = {
      # settings
    };
  tokenFile = "value";
};
```

## Configuration Options

The following options are specific to this stack (in addition to the common options defined in the template):

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `settingsFile` | `yaml settings` | `{}` | Structured configuration settings for alertmanager-ntfy. These values are serialized to YAML and provided to the container. <https://github.com/alexbakker/alertmanager-ntfy/blob/master/config.example.yml> |
| `tokenFile` | `nullOr path` | `null` | Path to a sensitive file (e.g., API key or cert) to be mounted into the container. Used as a config file for alertmanager-ntfy. |

