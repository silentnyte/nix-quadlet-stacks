# Homepage Stack

Hosts a customizable application dashboard

**Official Documentation & Config Instructions**: <https://gethomepage.dev/>

## Overview

This stack is configured using `hmStacks.homepage` in your host's configurations.
For common configurations (directories, proxy, dashboard integration), see the [template stack README](../template/README.md).

## Example Hub-Side Configuration (`systems/<host>/stacks-vops.nix`)

Add the following code snippet to your machine's configuration to enable and configure the stack:

```nix
hmStacks.homepage = {
  enable = true;
  imageVersion = "x.y.z"; # Replace with desired version tag
  port = "3000";
  settingsBookmarksFile = {
      # settings
    };
  settingsDockerFile = {
      # settings
    };
  settingsFile = {
      # settings
    };
  settingsServicesFile = {
      # settings
    };
  settingsWidgetsFile = {
      # settings
    };
};
```

## Configuration Options

The following options are specific to this stack (in addition to the common options defined in the template):

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `settingsBookmarksFile` | `yaml settings` | `None` | Homepage bookmarks configuration. <https://gethomepage.dev/configs/bookmarks> |
| `settingsDockerFile` | `yaml settings` | `None` | Homepage docker configuration. <https://gethomepage.dev/configs/docker> |
| `settingsFile` | `yaml settings` | `None` | Structured configuration settings for Homepage. These values are serialized to YAML and provided to the container. <https://gethomepage.dev/configs/settings/> |
| `settingsServicesFile` | `yaml settings` | `None` | Homepage services configuration. <https://gethomepage.dev/configs/services> |
| `settingsWidgetsFile` | `yaml settings` | `None` | Homepage widgets configuration. <https://gethomepage.dev/configs/info-widgets/> |

