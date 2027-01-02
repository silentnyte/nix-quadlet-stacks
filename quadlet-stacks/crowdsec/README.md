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

## Example Configuration

*File: `systems/<host>/stacks-vops.nix`*

```nix
hmStacks.crowdsec = {
  enable = true;
  acquis = {
    collections = [ ];
    enable = false;
    sources = {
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
  agentUsername = "remote_agent";
  dashboardReader = {
    enable = true;
    password = config.sops.secrets."crowdsec/password".path;
    username = "dashboard_reader";
  };
  firewallBouncer = {
    enable = false;
    filters = [ ];
    key = config.sops.secrets."crowdsec/key".path;
  };
  lapiHost = "crowdsec:8080";
  lapiScheme = "value";
  remoteAgent = {
    enable = false;
    lapiKey = config.sops.secrets."crowdsec/lapi_key".path;
  };
  settings = {
      # settings
    };
  traefikBouncer = {
    clientTrustedIPs = [ ];
    enable = true;
    forwardedHeadersTrustedIPs = [ ];
    key = config.sops.secrets."crowdsec/key".path;
    pluginVersion = "x.y.z"; # Replace with desired version tag
  };
  whitelistCIDRs = [ ];
};
```

## Configuration Options

> Common stack options (storage paths, proxy, metrics) are documented in [ARCHITECTURE.md](../../ARCHITECTURE.md#5-common-stack-options).

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `acquis.collections` | `listOf str` | `[ ]` | Collections to install. These will be joined by spaces and passed as the `COLLECTIONS` environment variable. <https://app.crowdsec.net/hub/collections> |
| `acquis.enable` | `bool` | `false` | Enable CrowdSec acquis log collection. |
| `acquis.sources` | `attrsOf submodule` | `{ }` | Acquisitions settings for CrowdSec. Each attribute set value will be mapped to an acquis configuration. <https://docs.crowdsec.net/docs/next/log_processor/data_sources/intro> |
| `acquis.sources.<name>.labels` | `submodule` | `{ }` | A map of labels to add to the event. The type label is mandatory, and used by the Security Engine to choose which parser to use. <https://docs.crowdsec.net/docs/next/log_processor/data_sources/intro#labels> |
| `acquis.sources.<name>.labels.type` | `str` | `None` |  |
| `acquis.sources.<name>.log_level` | `str` | `"info"` | Log level to use in the datasource |
| `acquis.sources.<name>.source` | `str` | `None` | Which type of datasource to use |
| `agentPassword` | `path` | `None` | Path to the sops-managed password file for the CrowdSec remote agent LAPI account. |
| `agentUsername` | `str` | `"remote_agent"` | Username for the CrowdSec remote agent LAPI account. |
| `dashboardReader.enable` | `bool` | `!config.hmStacks.crowdsec.remoteAgent.enable && config.hmStacks.homepage.enable` | Provision a dedicated CrowdSec LAPI machine account for dashboard widgets (e.g., Homepage) and wire it into Homepage. |
| `dashboardReader.password` | `null or path` | `null` | Path to the sops-managed password file for the dashboard reader LAPI account. |
| `dashboardReader.username` | `str` | `"dashboard_reader"` | CrowdSec LAPI machine username for dashboard widgets. |
| `firewallBouncer.enable` | `bool` | `false` | Enable CrowdSec bouncer for host firewall (nftables). This auto-registers the bouncer key in CrowdSec and publishes LAPI on 127.0.0.1 for the host service. |
| `firewallBouncer.filters` | `listOf str` | `[ "_SYSTEMD_UNIT=sshd.service" ]` | Systemd journal filters for log acquisition. |
| `firewallBouncer.key` | `path` | `None` | Bouncer key for host firewall bouncer. |
| `lapiHost` | `str` | `"crowdsec:8080"` | Host of the CrowdSec LAPI server. |
| `lapiScheme` | `one of "http", "https"` | `if config.hmStacks.crowdsec.remoteAgent.enable then "https" else "http"` | Scheme of the CrowdSec LAPI server (`https` by default for remote agents, `http` for local container-to-container LAPI). |
| `remoteAgent.enable` | `bool` | `false` | Enable Remote Agent mode for CrowdSec. Disables local API. |
| `remoteAgent.lapiKey` | `null or path` | `null` | Path to the LAPI TLS server private key file (`LAPI_KEY_FILE`). |
| `settings` | `path or YAML 1.1 value` | `{ }` | Structured configuration settings for CrowdSec. Serialized to YAML and mounted via `stack-files`. Override with a custom path to supply an external file. <https://docs.crowdsec.net/docs/configuration/crowdsec_configuration/> |
| `traefikBouncer.clientTrustedIPs` | `listOf str` | `[ "127.0.0.1/32" "::1/128" "172.16.0.0/12" ] ++ config.hmStacks.common.trustedSiteCIDRs` | List of trusted IPs for Traefik bouncer. |
| `traefikBouncer.enable` | `bool` | `config.hmStacks.crowdsec.enable && config.hmStacks.traefik.enable` | Enable CrowdSec bouncer for Traefik. This adds the CrowdSec bouncer plugin to Traefik and automatically adds it to the public middleware. Requires traefik to be enabled. |
| `traefikBouncer.forwardedHeadersTrustedIPs` | `listOf str` | `[ ]` | List of upstream proxy CIDRs trusted to supply X-Forwarded-For headers to the CrowdSec bouncer. Defaults to hmStacks.traefik.trustedProxies plus hmStacks.traefik.proxyValidation.edgeIP when enabled. |
| `traefikBouncer.key` | `path` | `None` | Bouncer key for Traefik plugin. |
| `traefikBouncer.pluginVersion` | `str` | - | The specific Traefik bouncer plugin version to deploy. |
| `whitelistCIDRs` | `listOf str` | `[ "127.0.0.1/32" "::1/128" "100.64.0.0/10" "fd7a:115c:a1e0::/48" ] ++ config.hmStacks.common.trustedSiteCIDRs` | List of CIDRs to whitelist in CrowdSec parser. |

