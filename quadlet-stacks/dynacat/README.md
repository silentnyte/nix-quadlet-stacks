# Dynacat Stack

Dynamic dashboard for aggregating feeds, widgets, and services

**Official Documentation & Config Instructions**: <https://dynacat.artur.zone>

## Example Configuration

*File: `systems/<host>/stacks-vops.nix`*

```nix
hmStacks.dynacat = {
  enable = true;
  imageVersion = "x.y.z"; # Replace with desired version tag
  adminUser = {
    displayName = "value";
    email = "admin@example.com";
    userName = "admin";
  };
  authSecret = config.sops.secrets."dynacat/auth_secret".path;
  pages = {
    "entry-name" = {
      columns = [ ];
      name = "‹name›";
      rank = 1000;
    };
  };
  settings = {
      # settings
    };
  oidc = {
    enable = true;
    clientSecret = config.sops.secrets."dynacat/oidc_client_secret".path;
    clientSecretHash = config.sops.secrets."dynacat/oidc_client_secret_hash".path;
  };
};
```

## Configuration Options

> Common stack options (storage paths, proxy, metrics) are documented in [ARCHITECTURE.md](../../ARCHITECTURE.md#5-common-stack-options).

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `adminUser.displayName` | `null or str` | `null` | Optional human-readable display name. |
| `adminUser.email` | `str` | `"admin@example.com"` | Email address for account setup, notifications, or TLS certificates. |
| `adminUser.userName` | `str` | `"admin"` | Login username. |
| `authSecret` | `null or path` | `null` | Path to the secret key file used for authentication session encryption. |
| `pages` | `attrsOf submodule` | `{ }` | Declarative Dynacat pages rendered to individual pages/<name>.yml files and included in dynacat.yml. |
| `pages.<name>.columns` | `listOf submodule` | `None` | The columns to display on the page. |
| `pages.<name>.name` | `str` | `"‹name›"` | The display name/tab title of the page. Defaults to the attribute name. |
| `pages.<name>.rank` | `signed integer` | `1000` | Display order of the page after Home (lower values appear first). |
| `settings` | `path or YAML 1.1 value` | `{ }` | Structured configuration settings for Dynacat. Serialized to YAML and mounted via `stack-files`. Override with a custom path to supply an external file. <https://dynacat.artur.zone/#configuration> |

## OIDC SSO Integration

This stack has built-in support for single sign-on (SSO) authentication using Authelia OIDC.
Enable it in your host's configuration under `hmStacks.dynacat.oidc.enable = true`.
For options and group definitions, refer to the [ARCHITECTURE.md OIDC section](../../ARCHITECTURE.md#6-oidc-sso-integration).

