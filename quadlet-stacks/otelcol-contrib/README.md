# OTel Collector Stack

Collects and routes telemetry data.

**Official Documentation & Config Instructions**: <https://opentelemetry.io/docs/collector/>

## Overview

This stack is configured using `hmStacks.otelcol-contrib` in your host's configurations.
For common configurations (directories, proxy, dashboard integration), see the [template stack README](../template/README.md).

## Example Hub-Side Configuration (`systems/<host>/stacks-vops.nix`)

Add the following code snippet to your machine's configuration to enable and configure the stack:

```nix
hmStacks.otelcol-contrib = {
  enable = true;
  imageVersion = "x.y.z"; # Replace with desired version tag
  openobserveToken = config.sops.secrets."otelcol-contrib/openobserve_token".path;
  settingsFile = {
      # settings
    };
  useSocketProxy = true;
};
```

## Configuration Options

The following options are specific to this stack (in addition to the common options defined in the template):

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `openobserveToken` | `path` | `None` | Path to the base64-encoded OpenObserve admin password secret file. |
| `settingsFile` | `YAML 1.1 value` | `None` | Structured configuration settings for OTel Collector. These values are serialized to YAML and provided to the container. <https://opentelemetry.io/docs/collector/configuration/> |
| `socketHost` | `str` | `"tcp://docker-socket-proxy:2375" *(read-only)*` | Computed socket host for environment variables |
| `useSocketProxy` | `bool` | `config.hmStacks.docker-socket-proxy.enable` | Whether to access the Podman socket through the read-only proxy for the otelcol-contrib stack. Will be enabled by default if the 'docker-socket-proxy' stack is enabled. |

