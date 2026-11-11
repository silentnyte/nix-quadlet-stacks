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

## Example Configuration

*File: `systems/<host>/stacks-vops.nix`*

```nix
hmStacks.homeassistant = {
  enable = true;
  imageVersion = "x.y.z"; # Replace with desired version tag
  customComponents = {
    "entry-name" = {
      domain = "value";
      enable = true;
      hash = "value";
      manageVersion = "x.y.z"; # Replace with desired version tag
      package = "value";
      stripRoot = false;
      url = "value";
      version = "x.y.z"; # Replace with desired version tag
    };
  };
  enableHacs = true;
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

> Common stack options (storage paths, proxy, metrics) are documented in the [template stack README](../template/README.md).

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `customComponents` | `attrsOf submodule` | `{ }` | Declarative Home Assistant custom components to provision into `custom_components/<domain>`. Supports any custom component via `url`/`version`/`hash` or a direct `package`. |
| `customComponents.<name>.domain` | `str` | `<name>` | Target subdirectory name under `custom_components/` (the Home Assistant integration domain). |
| `customComponents.<name>.enable` | `bool` | `package != null` | Whether to provision this custom component (enabled automatically when a package or version, url, and hash are provided). |
| `customComponents.<name>.hash` | `null or str` | `null` | SRI hash for the custom component archive. |
| `customComponents.<name>.manageVersion` | `bool` | - | Whether Nix should strictly enforce the installed version via a `.nix_version` marker file. When `true` (default), Nix overwrites the component whenever `version` (or `package`) changes. When `false` (e.g. for HACS), Nix only bootstraps the component if the target directory is missing or empty, allowing it to self-update via the Home Assistant UI. |
| `customComponents.<name>.package` | `null or package` | `pkgs.fetchzip { ... } (when version, url, and hash are set)` | Derivation containing the custom component files (defaults to fetching `url` with `hash`, or can be set directly to a Nix package such as `pkgs.home-assistant-custom-components.<name>`). |
| `customComponents.<name>.stripRoot` | `bool` | `false` | Whether to strip the top-level directory when extracting the archive. |
| `customComponents.<name>.url` | `null or str` | `null` | Download URL for the custom component archive. |
| `customComponents.<name>.version` | `null or str` | - | Release version of the custom component. |
| `enableHacs` | `bool` | `true` | Whether to bootstrap the HACS custom component. |
| `settings` | `YAML 1.1 value` | `{ }` | Structured configuration settings for Home Assistant. These values are serialized and provided to the container as a package via `packages/nix_settings.yaml`. <https://www.home-assistant.io/docs/configuration/packages/> |
| `settingsFile` | `null or path` | `<derivation nix_settings.yaml>` | Generated configuration YAML file mounted into Home Assistant as `packages/nix_settings.yaml`. |
| `trustedProxies` | `listOf str` | `[ "127.0.0.1/32" "::1/128" "127.0.0.1/32" "10.0.1.0/24" ]` | List of trusted reverse proxy IP addresses or subnets (in CIDR notation) to allow in Home Assistant's HTTP configuration (`.storage/http`). |

## OIDC SSO Integration

This stack has built-in support for single sign-on (SSO) authentication using Authelia OIDC.
Enable it in your host's configuration under `hmStacks.homeassistant.oidc.enable = true`.
For options and group definitions, refer to the [OIDC template section](../template/README.md#oidc-configuration).

