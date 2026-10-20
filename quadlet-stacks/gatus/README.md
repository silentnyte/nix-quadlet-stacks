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
  extraEndpoints = [ ];
  ntfyAdminToken = config.sops.secrets."gatus/ntfy_admin_token".path;
  settingsFile = {
      # settings
    };
};
```

## Configuration Options

The following options are specific to this stack (in addition to the common options defined in the template):

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `extraEndpoints` | `listOf (attribute set)` | `[ ]` | List of additional Gatus endpoint definitions to monitor directly. <https://gatus.io/docs/endpoints> |
| `ntfyAdminToken` | `null or path` | `"<dummy-secret>"` | Path to the ntfy admin token secret file (NTFY_ADMIN_TOKEN). |
| `settingsFile` | `YAML 1.1 value` | `None` | Structured configuration settings for Gatus. These values are serialized to YAML and provided to the container. <https://gatus.io/docs> |

