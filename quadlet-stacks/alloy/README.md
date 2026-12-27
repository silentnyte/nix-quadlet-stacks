# Alloy Stack

Collects, processes, and routes telemetry data

**Official Documentation & Config Instructions**: <https://grafana.com/docs/alloy/latest/>

## Example Configuration

*File: `systems/<host>/stacks-vops.nix`*

```nix
hmStacks.alloy = {
  enable = true;
  imageVersion = "x.y.z"; # Replace with desired version tag
  extraDropPatterns = [ ];
  hostLogging = {
    alertTier = 5;
    enable = true;
    unitAlertTiers = {
        # settings
      };
  };
  openobserveToken = config.sops.secrets."alloy/openobserve_token".path;
  scrapeBlockyQueryLogs = true;
  scrapeNodeExporter = false;
  scrapeTraefikAccessLogs = true;
  settings = "";
};
```

## Configuration Options

> Common stack options (storage paths, proxy, metrics) are documented in [ARCHITECTURE.md](../../ARCHITECTURE.md#5-common-stack-options).

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `extraDropPatterns` | `listOf str` | `[ ]` | Additional regex patterns dropped in Alloy `loki.process` to suppress noisy log lines. |
| `hostLogging.alertTier` | `one of 5, 4, 3, 2, 0` | `5` | Default alert promotion/demotion tier (5, 4, 3, 2, 0) for host systemd and kernel logs. |
| `hostLogging.enable` | `bool` | `true` | Whether to scrape host systemd and kernel journal logs alongside container logs. |
| `hostLogging.unitAlertTiers` | `attrsOf (one of 5, 4, 3, 2, 0)` | `{ }` | Per-unit `service_name` regex/name overrides for host log alert tiers (5, 4, 3, 2, 0). |
| `openobserveToken` | `null or path` | `null` | Path to a sensitive file (e.g., API key or cert) to be mounted into the container. |
| `scrapeBlockyQueryLogs` | `bool` | `true` | Whether to mount and scrape Blocky CSV query logs. |
| `scrapeNodeExporter` | `bool` | `false` | Whether to scrape host Prometheus Node Exporter metrics on `host.containers.internal:9100`. |
| `scrapeTraefikAccessLogs` | `bool` | `true` | Whether to mount and scrape Traefik JSON access logs. |
| `settings` | `path or strs concatenated with "\n"` | `""` | Structured configuration settings (Alloy syntax) for Alloy. Provided to the container via `stack-files`. Override with a custom path to supply an external file. <https://grafana.com/docs/alloy/latest/configure/> |

