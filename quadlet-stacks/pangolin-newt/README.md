# Pangolin Newt Stack

Provides lightweight, client-side agent for the Pangolin

**Official Documentation & Config Instructions**: <https://docs.pangolin.net/manage/sites/understanding-sites#newt-site-recommended>

## Overview

This stack is configured using `hmStacks.pangolin-newt` in your host's configurations.
For common configurations (directories, proxy, dashboard integration), see the [template stack README](../template/README.md).

## Example Hub-Side Configuration (`systems/<host>/stacks-vops.nix`)

Add the following code snippet to your machine's configuration to enable and configure the stack:

```nix
hmStacks.pangolin-newt = {
  enable = true;
  imageVersion = "x.y.z"; # Replace with desired version tag
  newtId = config.sops.secrets."pangolin-newt/newt_id".path;
  newtSecret = config.sops.secrets."pangolin-newt/newt_secret".path;
  pangolinEndpoint = config.sops.secrets."pangolin-newt/pangolin_endpoint".path;
  useSocketProxy = true;
};
```

## Configuration Options

The following options are specific to this stack (in addition to the common options defined in the template):

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `newtId` | `path` | `None` | Path to a sensitive file (e.g., API key or cert) to be mounted into the container. |
| `newtSecret` | `path` | `None` | Path to a sensitive file (e.g., API key or cert) to be mounted into the container. |
| `pangolinEndpoint` | `path` | `None` | Path to a sensitive file (e.g., API key or cert) to be mounted into the container. |
| `socketHost` | `str` | `"tcp://docker-socket-proxy:2375" *(read-only)*` | Computed socket host for environment variables |
| `useSocketProxy` | `bool` | `config.hmStacks.docker-socket-proxy.enable` | Whether to access the Podman socket through the read-only proxy for the pangolin-newt stack. Will be enabled by default if the 'docker-socket-proxy' stack is enabled. |

