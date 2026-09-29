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
  acquis = {
    collections = [ ];
    enable = false;
    settingsAcquisFile = {
      "entry-name" = {
        labels = {
          type = "value";
        };
        log_level = "info";
        source = "value";
      };
    };
  };
  agentPassword = config.sops.secrets."crowdsec/agent_password".path;
  agentUsername = config.sops.secrets."crowdsec/agent_username".path;
  lapiHost = "crowdsec:8080";
  lapiScheme = "http";
  noHubUpgrade = true;
  remoteAgent = {
    enable = false;
    lapiCertFile = config.sops.secrets."crowdsec/lapi_cert_file".path;
    lapiKeyFile = config.sops.secrets."crowdsec/lapi_key_file".path;
  };
  settingsFile = {
      # settings
    };
  traefikBouncer = {
    clientTrustedIPs = [ ];
    enable = true;
    key = config.sops.secrets."crowdsec/key".path;
    pluginVersion = "alpine3.23";
  };
  useSocketProxy = true;
};
```

## Configuration Options

The following options are specific to this stack (in addition to the common options defined in the template):

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `acquis.collections` | `listOf str` | `[ ]` | Collections to install. These will be joined by spaces and passed as the `COLLECTIONS` environment variable. <https://app.crowdsec.net/hub/collections> |
| `acquis.enable` | `bool` | `false` | Enable CrowdSec acquis log collection. |
| `acquis.settingsAcquisFile` | `attrsOf submodule` | `{ }` | Acquisitions settings for CrowdSec. Each attribute set value will be mapped to an acquis configuration. <https://docs.crowdsec.net/docs/next/log_processor/data_sources/intro> |
| `acquis.settingsAcquisFile.<name>.labels` | `submodule` | `{ }` | A map of labels to add to the event. The type label is mandatory, and used by the Security Engine to choose which parser to use. <https://docs.crowdsec.net/docs/next/log_processor/data_sources/intro#labels> |
| `acquis.settingsAcquisFile.<name>.labels.type` | `str` | `None` |  |
| `acquis.settingsAcquisFile.<name>.log_level` | `str` | `"info"` | Log level to use in the datasource |
| `acquis.settingsAcquisFile.<name>.source` | `str` | `None` | Which type of datasource to use |
| `agentPassword` | `path` | `None` | Agent password for API access |
| `agentUsername` | `path` | `None` | Agent username for API access |
| `lapiHost` | `str` | `"crowdsec:8080"` | Host of the CrowdSec LAPI server. |
| `lapiScheme` | `str` | `"http"` | Scheme of the CrowdSec LAPI server (http or https). |
| `noHubUpgrade` | `bool` | `true` | Disable automatic CrowdSec Hub updates and upgrades on container start. Prevents long startup delays (~90s on slower/ARM devices) that cause Traefik to race ahead and fail bouncer healthchecks. Scheduled updates continue to run via the crowdsec-upgrade systemd timer. |
| `remoteAgent.enable` | `bool` | `false` | Enable Remote Agent mode for CrowdSec. Disables local API. |
| `remoteAgent.lapiCertFile` | `null or path` | `null` | Path to the LAPI certificate file for TLS authentication. |
| `remoteAgent.lapiKeyFile` | `null or path` | `null` | Path to the LAPI key file for TLS authentication. |
| `settingsFile` | `YAML 1.1 value` | `{ }` | Structured configuration settings for CrowdSec. These values are serialized to YAML and provided to the container. <https://docs.crowdsec.net/docs/configuration/crowdsec_configuration/> |
| `socketHost` | `str` | `"tcp://docker-socket-proxy:2375" *(read-only)*` | Computed socket host for environment variables |
| `traefikBouncer.clientTrustedIPs` | `listOf str` | `[ "192.0.2.1/16" "172.16.0.0/12" "192.168.0.0/16" ]` | List of trusted IPs for Traefik bouncer. |
| `traefikBouncer.enable` | `bool` | `true` | Enable CrowdSec bouncer for Traefik. This adds the CrowdSec bouncer plugin to Traefik and automatically adds it to the public middleware. Requires traefik to be enabled. |
| `traefikBouncer.key` | `path` | `None` | Bouncer key for Traefik plugin. |
| `traefikBouncer.pluginVersion` | `str` | `"v1.5.1"` | The specific container image tag/version to deploy for bouncer plugin. |
| `useSocketProxy` | `bool` | `config.hmStacks.docker-socket-proxy.enable` | Whether to access the Podman socket through the read-only proxy for the crowdsec stack. Will be enabled by default if the 'docker-socket-proxy' stack is enabled. |

