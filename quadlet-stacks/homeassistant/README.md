# Home Assistant Stack

Controls and automates smart home devices

**Official Documentation & Config Instructions**: <https://www.home-assistant.io/docs/>

## Overview

This stack is configured using `hmStacks.homeassistant` in your host's configurations.
For common configurations (directories, proxy, dashboard integration), see the [template stack README](../template/README.md).

## Example Hub-Side Configuration (`systems/<host>/stacks-vops.nix`)

Add the following code snippet to your machine's configuration to enable and configure the stack:

```nix
hmStacks.homeassistant = {
  enable = true;
  imageVersion = "x.y.z"; # Replace with desired version tag
  enableDbusPatch = true;
  enableDhcpWatcher = true;
  settings = "value";
  settingsFile = "value";
};
```

## Configuration Options

The following options are specific to this stack (in addition to the common options defined in the template):

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `enableDbusPatch` | `bool` | `true` | Whether to deploy the DBus user namespace patch for Bluetooth support in rootless containers. |
| `enableDhcpWatcher` | `bool` | `true` | Whether to enable the DHCP discovery watcher (grants the CAP_NET_RAW capability to allow discovery of new devices on the network). |
| `settings` | `nullOr yaml.type` | `null` | Alias for `settingsFile`. |
| `settingsFile` | `nullOr yaml.type` | `null` | Structured configuration settings for Home Assistant. These values are serialized to YAML and provided to the container as `configuration.yaml`. If you want to configure settings entirely through the UI without a managed configuration file, set this option to `null`. <https://www.home-assistant.io/docs/configuration/> |

