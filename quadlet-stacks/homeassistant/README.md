# Home Assistant Stack

Controls and automates smart home devices

**Official Documentation & Config Instructions**: <https://www.home-assistant.io/docs/>

## Additional Instructions & Links

### Custom Components Management:
- **HACS (`customComponents.hacs`)**: Bootstrapped declaratively by Nix if not already
  present in `custom_components/hacs`. Once installed, Nix leaves the directory untouched
  so HACS can self-update via the Home Assistant UI.
  Docs: <https://www.hacs.xyz/docs/use/download/download/#to-download-hacs-container>

- **OIDC (`customComponents.oidc` / `hass-oidc-auth`)**: Strictly version-managed and pinned
  by Nix. Because authentication is required at boot, updating and rollbacks are kept declarative
  in Nix to avoid lockout risks.
  Integration: <https://github.com/christiaangoossens/hass-oidc-auth>
  Authelia Provider Docs: <https://github.com/christiaangoossens/hass-oidc-auth/blob/main/docs/provider-configurations/authelia.md>
  Configuration Docs: <https://github.com/christiaangoossens/hass-oidc-auth/blob/main/docs/configuration.md>

## Overview

This stack is configured using `hmStacks.homeassistant` in your host's configurations.
For common configurations (directories, proxy, dashboard integration), see the [template stack README](../template/README.md).

## Example Hub-Side Configuration (`systems/<host>/stacks-vops.nix`)

Add the following code snippet to your machine's configuration to enable and configure the stack:

```nix
hmStacks.homeassistant = {
  enable = true;
  imageVersion = "x.y.z"; # Replace with desired version tag
  customComponents = {
    hacs = {
      enable = false;
      hash = "value";
      version = "x.y.z"; # Replace with desired version tag
    };
    oidc = {
      enable = false;
      hash = "value";
      version = "x.y.z"; # Replace with desired version tag
    };
  };
  enableDbusPatch = false;
  enableDhcpWatcher = true;
  settings = {
      # settings
    };
  settingsFile = {
      # settings
    };
  trustedProxies = [ ];
  oidc = {
    enable = true;
    clientSecret = config.sops.secrets."homeassistant/oidc_client_secret".path;
    clientSecretHash = config.sops.secrets."homeassistant/oidc_client_secret_hash".path;
  };
};
```

## Configuration Options

The following options are specific to this stack (in addition to the common options defined in the template):

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `customComponents.hacs.enable` | `bool` | `false` | Whether to install HACS (enabled automatically when version and hash are set). |
| `customComponents.hacs.hash` | `null or str` | `null` | SRI hash for HACS release zip. |
| `customComponents.hacs.version` | `null or str` | - | HACS release version. |
| `customComponents.oidc.enable` | `bool` | `false` | Whether to install hass-oidc-auth (enabled automatically when version and hash are set). |
| `customComponents.oidc.hash` | `null or str` | `null` | SRI hash for hass-oidc-auth release zip. |
| `customComponents.oidc.version` | `null or str` | - | hass-oidc-auth release version. |
| `enableDbusPatch` | `bool` | `false` | Whether to deploy the DBus user namespace patch for Bluetooth support in rootless containers. |
| `enableDhcpWatcher` | `bool` | `true` | Whether to enable the DHCP discovery watcher (grants the CAP_NET_RAW capability to allow discovery of new devices on the network). |
| `settings` | `YAML 1.1 value` | `{ }` | Structured configuration settings for Home Assistant. These values are merged and provided to the container via `settingsFile`. <https://www.home-assistant.io/docs/configuration/> |
| `settingsFile` | `null or path` | `<derivation configuration.yaml>` | Generated configuration YAML file mounted into Home Assistant as `configuration.yaml`. |
| `trustedProxies` | `listOf str` | `[ "127.0.0.1/32" "::1/128" "127.0.0.1/32" "10.0.1.11/32" ]` | List of trusted reverse proxy IP addresses or subnets (in CIDR notation) to allow in Home Assistant's HTTP configuration (`.storage/http`). |

## OIDC SSO Integration

This stack has built-in support for single sign-on (SSO) authentication using Authelia OIDC.
Enable it in your host's configuration under `hmStacks.homeassistant.oidc.enable = true`.
For options and group definitions, refer to the [OIDC template section](../template/README.md#oidc-configuration).

