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
  useSocketProxy = true;
};
```

## Configuration Options

The following options are specific to this stack (in addition to the common options defined in the template):

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `settingsBookmarksFile` | `YAML 1.1 value` | `None` | Homepage bookmarks configuration. <https://gethomepage.dev/configs/bookmarks> |
| `settingsDockerFile` | `YAML 1.1 value` | `None` | Homepage docker configuration. <https://gethomepage.dev/configs/docker> |
| `settingsFile` | `YAML 1.1 value` | `None` | Structured configuration settings for Homepage. These values are serialized to YAML and provided to the container. <https://gethomepage.dev/configs/settings/> |
| `settingsServicesFile` | `YAML 1.1 value` | `None` | Homepage services configuration. <https://gethomepage.dev/configs/services> |
| `settingsWidgetsFile` | `YAML 1.1 value` | `None` | Homepage widgets configuration. <https://gethomepage.dev/configs/info-widgets/> |
| `socketHost` | `str` | `"tcp://docker-socket-proxy:2375" *(read-only)*` | Computed socket host for environment variables |
| `useSocketProxy` | `bool` | `config.hmStacks.docker-socket-proxy.enable` | Whether to access the Podman socket through the read-only proxy for the homepage stack. Will be enabled by default if the 'docker-socket-proxy' stack is enabled. |

