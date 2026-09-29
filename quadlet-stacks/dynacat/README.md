# Dynacat Stack

Dynamic dashboard for aggregating feeds, widgets, and services

**Official Documentation & Config Instructions**: <https://dynacat.artur.zone>

## Overview

This stack is configured using `hmStacks.dynacat` in your host's configurations.
For common configurations (directories, proxy, dashboard integration), see the [template stack README](../template/README.md).

## Example Hub-Side Configuration (`systems/<host>/stacks-vops.nix`)

Add the following code snippet to your machine's configuration to enable and configure the stack:

```nix
hmStacks.dynacat = {
  enable = true;
  imageVersion = "x.y.z"; # Replace with desired version tag
  authSecret = config.sops.secrets."dynacat/auth_secret".path;
  extraPages = [ ];
  homeTemplate = ''
    - name: Home
      columns:
        - size: small
          widgets:
            - type: search
            - type: clock
              hour-format: 24h
        - size: full
          widgets:
            - type: bookmarks
              groups:
                - title: Quick Links
                  links:
                    - title: Dynacat Docs
                      url: https://dynacat.artur.zone
  '';
  settings = {
    pages = [ ];
  };
  settingsFile = {
      # settings
    };
  systemPage = {
    columns = [ ];
    name = "ci";
  };
  systemPageFile = config.sops.secrets."dynacat/system_page_file".path;
  systemPageName = "ci";
  useSocketProxy = true;
  userCss = "";
  oidc = {
    enable = true;
    clientSecret = config.sops.secrets."dynacat/oidc_client_secret".path;
    clientSecretHash = config.sops.secrets."dynacat/oidc_client_secret_hash".path;
  };
};
```

## Configuration Options

The following options are specific to this stack (in addition to the common options defined in the template):

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `authSecret` | `null or path` | `null` | Path to the secret key file used for authentication session encryption. |
| `extraPages` | `listOf str` | `[ ]` | List of extra page names to include in dynacat.yml (e.g. ['m1s', 'vps']). |
| `homeTemplate` | `strs concatenated with "\n"` | `'' - name: Home columns: - size: small widgets: - type: search - type: clock hour-format: 24h - size: full widgets: - type: bookmarks groups: - title: Quick Links links: - title: Dynacat Docs url: https://dynacat.artur.zone ''` | Initial seed template for pages/home.yml if the file does not already exist. |
| `settings` | `submodule` | `{ }` | Structured configuration settings for Dynacat. These values are serialized to YAML and provided to the container as dynacat.yml. <https://dynacat.artur.zone/#configuration> |
| `settings.pages` | `listOf submodule` | `{ }` | Pages configuration for Dynacat. |
| `settingsFile` | `path` | `<derivation dynacat.yml>` | Generated configuration YAML file for Dynacat. |
| `socketHost` | `str` | `"tcp://docker-socket-proxy:2375" *(read-only)*` | Computed socket host for environment variables |
| `systemPage` | `submodule` | `{ }` | Structured configuration for the Nix-managed system page. |
| `systemPage.columns` | `listOf submodule` | `None` | The columns to display on the system page. |
| `systemPage.name` | `str` | `"ci"` | The name of the system page. |
| `systemPageFile` | `path` | `<derivation ci.yml>` | Generated YAML file for the Nix-managed system page. |
| `systemPageName` | `str` | `"ci"` | Name/tab title and filename for this system's Nix-managed container page. |
| `useSocketProxy` | `bool` | `config.hmStacks.docker-socket-proxy.enable` | Whether to access the Podman socket through the read-only proxy for the dynacat stack. Will be enabled by default if the 'docker-socket-proxy' stack is enabled. |
| `userCss` | `strs concatenated with "\n"` | `""` | Custom CSS to apply to Dynacat. |

## OIDC SSO Integration

This stack has built-in support for single sign-on (SSO) authentication using Authelia OIDC.
Enable it in your host's configuration under `hmStacks.dynacat.oidc.enable = true`.
For options and group definitions, refer to the [OIDC template section](../template/README.md#oidc-configuration).

