# Alloy Stack

Collects, processes, and routes telemetry data

**Official Documentation & Config Instructions**: <https://grafana.com/docs/alloy/latest/>

## Example Configuration

*File: `systems/<host>/stacks-vops.nix`*

```nix
hmStacks.alloy = {
  enable = true;
  imageVersion = "x.y.z"; # Replace with desired version tag
  openobserveToken = config.sops.secrets."alloy/openobserve_token".path;
  scrapeBlockyQueryLogs = true;
  scrapeTraefikAccessLogs = true;
  settingsFile = {
      # settings
    };
};
```

## Configuration Options

> Common stack options (storage paths, proxy, metrics) are documented in the [template stack README](../template/README.md).

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `openobserveToken` | `null or path` | `null` | Path to a sensitive file (e.g., API key or cert) to be mounted into the container. |
| `scrapeBlockyQueryLogs` | `bool` | `true` | Whether to mount and scrape Blocky CSV query logs. |
| `scrapeTraefikAccessLogs` | `bool` | `true` | Whether to mount and scrape Traefik JSON access logs. |
| `settingsFile` | `strs concatenated with "\n"` | `None` | Structured configuration settings for Alloy. These values are serialized and provided to the container. <https://grafana.com/docs/alloy/latest/configure/> |

