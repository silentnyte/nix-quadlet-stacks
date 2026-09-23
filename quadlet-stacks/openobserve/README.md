# OpenObserve Stack

Stores, visualizes and analyzes telemetry data.

**Official Documentation & Config Instructions**: <https://openobserve.ai/docs/>

## Overview

This stack is configured using `hmStacks.openobserve` in your host's configurations.
For common configurations (directories, proxy, dashboard integration), see the [template stack README](../template/README.md).

## Example Hub-Side Configuration (`systems/<host>/stacks-vops.nix`)

Add the following code snippet to your machine's configuration to enable and configure the stack:

```nix
hmStacks.openobserve = {
  enable = true;
  imageVersion = "x.y.z"; # Replace with desired version tag
  port = "5080";
  adminPassword = config.sops.secrets."openobserve/admin_password".path;
  adminPasswordBase64 = config.sops.secrets."openobserve/admin_password_base64".path;
  dashboards = [ ];
  enableConfigProvisioning = false;
  organization = "default";
  settingsAlertDestinationsFile = [ ];
  settingsAlertTemplatesFile = [ ];
  settingsAlertsFile = [ ];
  oidc = {
    enable = true;
    clientSecret = config.sops.secrets."openobserve/oidc_client_secret".path;
    clientSecretHash = config.sops.secrets."openobserve/oidc_client_secret_hash".path;
  };
};
```

## Configuration Options

The following options are specific to this stack (in addition to the common options defined in the template):

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `adminPassword` | `path` | `None` | Path to the OpenObserve root user password secret file (ZO_ROOT_USER_PASSWORD). |
| `adminPasswordBase64` | `path` | `None` | Path to the base64-encoded admin password secret file (ADMIN_PASSWORD_BASE64). |
| `dashboards` | `attrsOf (listOf path)` | `filterAttrs
        (_stackName: dashboards: dashboards != [])
        (
          mapAttrs
          (
            _stackName: stackCfg:
              if (stackCfg ? enable && stackCfg.enable && stackCfg ? openobserveDashboards)
              then stackCfg.openobserveDashboards
              else []
          )
          config.hmStacks
        )` | Attribute set of stack names to their dashboard JSON files |
| `enableConfigProvisioning` | `boolean` | `false` | Enable option |
| `organization` | `str` | `"default"` | The OpenObserve organization name. |
| `settingsAlertDestinationsFile` | `listOf path` | `[./provision/alert-destination-ntfy.json]` | List of OpenObserve alert destination JSON files to provision. These define where notifications are sent (e.g., Slack, ntfy). <https://openobserve.ai/docs/user-guide/management/alert-destinations/> |
| `settingsAlertTemplatesFile` | `listOf path` | `[./provision/alert-template-ntfy.json]` | List of OpenObserve alert template JSON files to provision. These templates define the format of alert notifications. <https://openobserve.ai/docs/user-guide/management/templates/> |
| `settingsAlertsFile` | `listOf path` | `[./provision/alert-warn-error-logs.json]` | List of OpenObserve alert JSON files to provision. These define the conditions that trigger notifications and link them to destinations. <https://openobserve.ai/docs/user-guide/alerts/alert-conditions/> |

## OIDC SSO Integration

This stack has built-in support for single sign-on (SSO) authentication using Authelia OIDC.
Enable it in your host's configuration under `hmStacks.openobserve.oidc.enable = true`.
For options and group definitions, refer to the [OIDC template section](../template/README.md#oidc-configuration).

