# Homepage Stack

Hosts a customizable application dashboard

**Official Documentation & Config Instructions**: <https://gethomepage.dev/>

## Example Configuration

*File: `systems/<host>/stacks-vops.nix`*

```nix
hmStacks.homepage = {
  enable = true;
  bookmarks = {
      # settings
    };
  docker = {
      # settings
    };
  services = {
      # settings
    };
  settings = {
      # settings
    };
  widgets = {
      # settings
    };
  oidc = {
    enable = true;
    clientSecret = config.sops.secrets."homepage/oidc_client_secret".path;
    clientSecretHash = config.sops.secrets."homepage/oidc_client_secret_hash".path;
  };
};
```

## Configuration Options

> Common stack options (storage paths, proxy, metrics) are documented in [ARCHITECTURE.md](../../ARCHITECTURE.md#5-common-stack-options).

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `bookmarks` | `path or YAML 1.1 value` | `[ ]` | Homepage bookmarks configuration structure. <https://gethomepage.dev/configs/bookmarks> |
| `docker` | `path or YAML 1.1 value` | `{ }` | Homepage docker configuration structure. <https://gethomepage.dev/configs/docker> |
| `services` | `path or YAML 1.1 value` | `[ ]` | Homepage services configuration structure. <https://gethomepage.dev/configs/services> |
| `settings` | `path or YAML 1.1 value` | `{ }` | Structured configuration settings for Homepage. Serialized to YAML and mounted via `stack-files`. Override with a custom path to supply an external file. <https://gethomepage.dev/configs/settings/> |
| `widgets` | `path or YAML 1.1 value` | `[ ]` | Homepage widgets configuration structure. <https://gethomepage.dev/configs/info-widgets/> |

## OIDC SSO Integration

This stack has built-in support for single sign-on (SSO) authentication using Authelia OIDC.
Enable it in your host's configuration under `hmStacks.homepage.oidc.enable = true`.
For options and group definitions, refer to the [ARCHITECTURE.md OIDC section](../../ARCHITECTURE.md#6-oidc-sso-integration).

