# Grafana Stack

Visualizes metrics, logs, and traces interactively

**Official Documentation & Config Instructions**: <https://grafana.com/docs/grafana/latest/>

## Overview

This stack is configured using `hmStacks.grafana` in your host's configurations.
For common configurations (directories, proxy, dashboard integration), see the [template stack README](../template/README.md).

## Example Hub-Side Configuration (`systems/<host>/stacks-vops.nix`)

Add the following code snippet to your machine's configuration to enable and configure the stack:

```nix
hmStacks.grafana = {
  enable = true;
  imageVersion = "x.y.z"; # Replace with desired version tag
  port = "3000";
  adminPassword = config.sops.secrets."grafana/admin_password".path;
  dashboards = [ ];
  settingsAlertingFile = {
      # settings
    };
  settingsDashboardProviderFile = {
      # settings
    };
  settingsDatasourcesFile = {
      # settings
    };
  settingsFile = {
      # settings
    };
  oidc = {
    enable = true;
    clientSecret = config.sops.secrets."grafana/oidc_client_secret".path;
    clientSecretHash = config.sops.secrets."grafana/oidc_client_secret_hash".path;
  };
};
```

## Configuration Options

The following options are specific to this stack (in addition to the common options defined in the template):

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `adminPassword` | `path` | `None` | Path to a sensitive file (e.g., API key or cert) to be mounted into the container. |
| `dashboards` | `attrsOf (listOf path)` | `filterAttrs
        (_stackName: dashboards: dashboards != [])
        (
          mapAttrs
          (
            _stackName: stackCfg:
              if (stackCfg ? enable && stackCfg.enable && stackCfg ? grafanaDashboards)
              then stackCfg.grafanaDashboards
              else []
          )
          config.hmStacks
        )` | Attribute set of stack names to their dashboard JSON files |
| `settingsAlertingFile` | `yaml settings` | `{apiVersion = 1` | Grafana alerting rules (alerting.yaml). <https://grafana.com/docs/grafana/latest/administration/provisioning/#alerting> |
| `settingsDashboardProviderFile` | `yaml settings` | `None` | Grafana dashboard provider configuration. <https://grafana.com/docs/grafana/latest/administration/provisioning/#dashboards> |
| `settingsDatasourcesFile` | `yaml settings` | `None` | Grafana datasources (datasources.yaml). <https://grafana.com/docs/grafana/latest/administration/provisioning/#data-sources> |
| `settingsPluginsFile` | `yaml settings` | `{apiVersion = 1; apps = [];}` | Grafana plugins provisioning configuration (plugins.yaml). <https://grafana.com/docs/grafana/latest/administration/provisioning/#plugins> |
| `plugins` | `listOf str` | `[]` | List of Grafana plugins to install via GF_INSTALL_PLUGINS environment variable. |
| `settingsFile` | `yaml settings` | `None` | Structured configuration settings for Grafana. These values are serialized to INI and provided to the container. <https://grafana.com/docs/grafana/latest/setup-grafana/configure-grafana/> |

## OIDC SSO Integration

This stack has built-in support for single sign-on (SSO) authentication using Authelia OIDC.
Enable it in your host's configuration under `hmStacks.grafana.oidc.enable = true`.
For options and group definitions, refer to the [OIDC template section](../template/README.md#oidc-configuration).

