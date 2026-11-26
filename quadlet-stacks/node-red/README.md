# Node-RED Stack

Flow-based low-code programming for event-driven applications

**Official Documentation & Config Instructions**: <https://nodered.org/docs/>

## Example Configuration

*File: `systems/<host>/stacks-vops.nix`*

```nix
hmStacks.node-red = {
  enable = true;
  imageVersion = "x.y.z"; # Replace with desired version tag
  credentialSecret = config.sops.secrets."node-red/credential_secret".path;
  enableProjects = false;
  settings = {
      # settings
    };
  oidc = {
    enable = true;
    clientSecret = config.sops.secrets."node-red/oidc_client_secret".path;
    clientSecretHash = config.sops.secrets."node-red/oidc_client_secret_hash".path;
  };
};
```

## Configuration Options

> Common stack options (storage paths, proxy, metrics) are documented in [ARCHITECTURE.md](../../ARCHITECTURE.md#5-common-stack-options).

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `credentialSecret` | `null or path` | `null` | Path to the secret file containing the Node-RED credential encryption key (NODE_RED_CREDENTIAL_SECRET). |
| `enableProjects` | `bool` | `false` | Whether to enable the Node-RED projects feature (Git integration). |
| `settings` | `null or path or strs concatenated with "\n"` | `null` | Optional configuration content or path for custom settings.js configuration file. |

## OIDC SSO Integration

This stack has built-in support for single sign-on (SSO) authentication using Authelia OIDC.
Enable it in your host's configuration under `hmStacks.node-red.oidc.enable = true`.
For options and group definitions, refer to the [ARCHITECTURE.md OIDC section](../../ARCHITECTURE.md#6-oidc-sso-integration).

