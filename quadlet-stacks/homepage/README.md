# Homepage Stack

Hosts a customizable application dashboard

**Official Documentation & Config Instructions**: <https://gethomepage.dev/>

## Example Configuration

*File: `systems/<host>/stacks-vops.nix`*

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
};
```

## Configuration Options

> Common stack options (storage paths, proxy, metrics) are documented in the [template stack README](../template/README.md).

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `settingsBookmarksFile` | `YAML 1.1 value` | `None` | Homepage bookmarks configuration. <https://gethomepage.dev/configs/bookmarks> |
| `settingsDockerFile` | `YAML 1.1 value` | `None` | Homepage docker configuration. <https://gethomepage.dev/configs/docker> |
| `settingsFile` | `YAML 1.1 value` | `None` | Structured configuration settings for Homepage. These values are serialized to YAML and provided to the container. <https://gethomepage.dev/configs/settings/> |
| `settingsServicesFile` | `YAML 1.1 value` | `None` | Homepage services configuration. <https://gethomepage.dev/configs/services> |
| `settingsWidgetsFile` | `YAML 1.1 value` | `None` | Homepage widgets configuration. <https://gethomepage.dev/configs/info-widgets/> |

