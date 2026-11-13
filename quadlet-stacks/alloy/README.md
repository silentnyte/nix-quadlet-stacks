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
  settings = "";
};
```

## Configuration Options

> Common stack options (storage paths, proxy, metrics) are documented in [ARCHITECTURE.md](../../ARCHITECTURE.md#5-common-stack-options).

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `openobserveToken` | `null or path` | `null` | Path to a sensitive file (e.g., API key or cert) to be mounted into the container. |
| `scrapeBlockyQueryLogs` | `bool` | `true` | Whether to mount and scrape Blocky CSV query logs. |
| `scrapeTraefikAccessLogs` | `bool` | `true` | Whether to mount and scrape Traefik JSON access logs. |
| `settings` | `path or strs concatenated with "\n"` | `""` | Structured configuration settings (Alloy syntax) for Alloy. Provided to the container via `stack-files`. Override with a custom path to supply an external file. <https://grafana.com/docs/alloy/latest/configure/> |

