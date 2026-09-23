# Pangolin CLI Stack

Official containerized version of the Pangolin CLI tool and VPN client

**Official Documentation & Config Instructions**: <https://github.com/fosrl/cli>

## Overview

This stack is configured using `hmStacks.pangolin-cli` in your host's configurations.
For common configurations (directories, proxy, dashboard integration), see the [template stack README](../template/README.md).

## Example Hub-Side Configuration (`systems/<host>/stacks-vops.nix`)

Add the following code snippet to your machine's configuration to enable and configure the stack:

```nix
hmStacks.pangolin-cli = {
  enable = true;
  imageVersion = "x.y.z"; # Replace with desired version tag
  clientId = config.sops.secrets."pangolin-cli/client_id".path;
  clientSecret = config.sops.secrets."pangolin-cli/client_secret".path;
  pangolinEndpoint = config.sops.secrets."pangolin-cli/pangolin_endpoint".path;
  useHostNetwork = true;
};
```

## Configuration Options

The following options are specific to this stack (in addition to the common options defined in the template):

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `clientId` | `path` | `None` | Path to the Pangolin client ID secret file (CLIENT_ID). |
| `clientSecret` | `path` | `None` | Path to the Pangolin client secret file (CLIENT_SECRET). |
| `pangolinEndpoint` | `path` | `None` | Path to the Pangolin endpoint secret file (PANGOLIN_ENDPOINT). |
| `useHostNetwork` | `bool` | `true` | Whether to use host networking. Required for the VPN client to manage host interfaces. |

