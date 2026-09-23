# Prometheus Stack

Collects and stores time-series monitoring metrics

**Official Documentation & Config Instructions**: <https://prometheus.io/docs/introduction/overview/>

## Overview

This stack is configured using `hmStacks.prometheus` in your host's configurations.
For common configurations (directories, proxy, dashboard integration), see the [template stack README](../template/README.md).

## Example Hub-Side Configuration (`systems/<host>/stacks-vops.nix`)

Add the following code snippet to your machine's configuration to enable and configure the stack:

```nix
hmStacks.prometheus = {
  enable = true;
  imageVersion = "x.y.z"; # Replace with desired version tag
  port = "9090";
  settingsFile = {
      # settings
    };
  settingsRulesFile = {
      # settings
    };
};
```

## Configuration Options

The following options are specific to this stack (in addition to the common options defined in the template):

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `settingsFile` | `yaml settings` | `None` | Structured configuration settings for Prometheus. These values are serialized to YAML and provided to the container. <https://prometheus.io/docs/prometheus/latest/configuration/configuration/> |
| `settingsRulesFile` | `yaml settings` | `None` | Prometheus alerting rules (rules.yml). <https://prometheus.io/docs/prometheus/latest/configuration/alerting_rules/> |

