# CrowdSec Stack

Provides collaborative threat prevention and IP blocking

**Official Documentation & Config Instructions**: <https://docs.crowdsec.net/>

## Additional Instructions & Links

### Client Registration
```bash
podman exec crowdsec cscli lapi register -u https://crowdsec.example.com
```

### Server Validation
```bash
podman exec crowdsec cscli machines list
podman exec crowdsec cscli machines validate <MACHINE_NAME>
```

## Overview

This stack is configured using `hmStacks.crowdsec` in your host's configurations.
For common configurations (directories, proxy, dashboard integration), see the [template stack README](../template/README.md).

## Example Hub-Side Configuration (`systems/<host>/stacks-vops.nix`)

Add the following code snippet to your machine's configuration to enable and configure the stack:

```nix
hmStacks.crowdsec = {
  enable = true;
  imageVersion = "x.y.z"; # Replace with desired version tag
  port = "8080";
  agentPassword = config.sops.secrets."crowdsec/agent_password".path;
  agentUsername = config.sops.secrets."crowdsec/agent_username".path;
  clientTrustedIPs = [ ];
  collections = [ ];
  key = config.sops.secrets."crowdsec/key".path;
  lapiHost = "${stack}:${cfg.port}";
  lapiScheme = "http";
  metricsPort = "6060";
  pluginVersion = "alpine3.23";
  settingsAcquisFile = {
    "entry-name" = {
      labels = {
              type = "value";
            };
      log_level = "info";
      source = "value";
    };
  };
  settingsFile = {
    # settings
  };
};
```

## Configuration Options

The following options are specific to this stack (in addition to the common options defined in the template):

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `agentPassword` | `path` | `None` | Agent password for API access |
| `agentUsername` | `path` | `None` | Agent username for API access |
| `clientTrustedIPs` | `listOf str` | `["192.0.2.1/16" "172.16.0.0/12" "192.168.0.0/16"]` | List of trusted IPs for Traefik bouncer. |
| `collections` | `listOf str` | `[]` | Collections to install. These will be joined by spaces and passed as the `COLLECTIONS` environment variable. <https://app.crowdsec.net/hub/collections> |
| `key` | `path` | `None` | Bouncer key for Traefik plugin. |
| `lapiHost` | `str` | `"${stack}:${cfg.port}"` | Host of the CrowdSec LAPI server. |
| `lapiScheme` | `str` | `"http"` | Scheme of the CrowdSec LAPI server (http or https). |
| `metricsPort` | `str` | `"6060"` | The internal container port for metrics endpoint. |
| `pluginVersion` | `str` | `"v1.5.1"` | The specific container image tag/version to deploy for bouncer plugin. |
| `settingsAcquisFile` | `attrsOf submodule` | `{}` | Acquisitions settings for CrowdSec. Each attribute set value will be mapped to an acquis configuration. <https://docs.crowdsec.net/docs/next/log_processor/data_sources/intro> |
| `settingsAcquisFile.*.labels` | `submodule` | `{}` | A map of labels to add to the event. The type label is mandatory, and used by the Security Engine to choose which parser to use. <https://docs.crowdsec.net/docs/next/log_processor/data_sources/intro#labels> |
| `settingsAcquisFile.*.labels.type` | `str` | `None` |  |
| `settingsAcquisFile.*.log_level` | `str` | `"info"` | Log level to use in the datasource |
| `settingsAcquisFile.*.source` | `str` | `None` | Which type of datasource to use |
| `settingsFile` | `yaml settings` | `{}` | Structured configuration settings for CrowdSec. These values are serialized to YAML and provided to the container. <https://docs.crowdsec.net/docs/configuration/crowdsec_configuration/> |

