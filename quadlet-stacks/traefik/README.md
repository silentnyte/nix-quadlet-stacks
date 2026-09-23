# Traefik Stack

Routes and load-balances HTTP networking traffic

**Official Documentation & Config Instructions**: <https://doc.traefik.io/traefik/>

## Overview

This stack is configured using `hmStacks.traefik` in your host's configurations.
For common configurations (directories, proxy, dashboard integration), see the [template stack README](../template/README.md).

## Example Hub-Side Configuration (`systems/<host>/stacks-vops.nix`)

Add the following code snippet to your machine's configuration to enable and configure the stack:

```nix
hmStacks.traefik = {
  enable = true;
  imageVersion = "x.y.z"; # Replace with desired version tag
  cfDnsApiToken = config.sops.secrets."traefik/cf_dns_api_token".path;
  domain = "value";
  dynamicConfig = {
      # settings
    };
  extraDynamicConfig = {
      # settings
    };
  metricsPort = "9100";
  settingsDynamicFile = config.sops.secrets."traefik/settings_dynamic_file".path;
  settingsTraefikFile = {
      # settings
    };
  subnet = "10.42.0";
};
```

## Configuration Options

The following options are specific to this stack (in addition to the common options defined in the template):

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `cfDnsApiToken` | `path` | `None` | Path to the Cloudflare DNS API token secret file (CF_DNS_API_TOKEN_FILE). |
| `domain` | `str` | `None` | Base domain for Traefik. <https://doc.traefik.io/traefik/routing/entrypoints/> |
| `dynamicConfig` | `yaml settings` | `None` | Dynamic configuration (raw attrset; used for build-time validation and file generation). <https://doc.traefik.io/traefik/reference/install-configuration/providers/docker/> |
| `extraDynamicConfig` | `attrs` | `{}` | Extra dynamic configuration to merge cleanly with the default dynamicConfig. Useful for importing remote routes without wiping out natively defined middlewares. |
| `metricsPort` | `str` | `"9100"` | The internal container port for metrics endpoint exposed to the reverse proxy or network. <https://doc.traefik.io/traefik/observability/metrics/prometheus/> |
| `settingsDynamicFile` | `path` | `yaml.generate "dynamic.yml" (lib.recursiveUpdate cfg.dynamicConfig cfg.extraDynamicConfig)` | Generated dynamic configuration YAML file mounted into Traefik. Defaults to a file generated from `dynamicConfig`. Override with a raw file path to bypass Nix-based generation and validation. <https://doc.traefik.io/traefik/reference/routing-configuration/other-providers/file/> |
| `settingsTraefikFile` | `yaml settings` | `None` | Structured configuration settings for Traefik. These values are serialized to YAML and provided to the container. <https://doc.traefik.io/traefik/reference/static-configuration/cli/> |
| `subnet` | `str` | `"10.42.0"` | First 3 octets of the subnet for the podman traefik proxy network (e.g. '10.42.0'). |

