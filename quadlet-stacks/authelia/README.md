# Authelia Stack

Provides Single Sign-On and user authentication

**Official Documentation & Config Instructions**: <https://www.authelia.com/integration/prologue/get-started/>

## Example Configuration

*File: `systems/<host>/stacks-vops.nix`*

```nix
hmStacks.authelia = {
  enable = true;
  imageVersion = "x.y.z"; # Replace with desired version tag
  accessControl = {
    extraRuleEntries = {
      "entry-name" = {
        rules = [ ];
        rulesOrder = 1000;
      };
    };
  };
  encryptionKey = config.sops.secrets."authelia/encryption_key".path;
  imageVersionRedisValkey = "x.y.z"; # Replace with desired version tag
  jwtSecret = config.sops.secrets."authelia/jwt_secret".path;
  sessionProvider = "memory";
  sessionSecret = config.sops.secrets."authelia/session_secret".path;
  settings = {
      # settings
    };
  oidc = {
    enable = true;
    clientSecret = config.sops.secrets."authelia/oidc_client_secret".path;
    clientSecretHash = config.sops.secrets."authelia/oidc_client_secret_hash".path;
  };
};
```

## Configuration Options

> Common stack options (storage paths, proxy, metrics) are documented in [ARCHITECTURE.md](../../ARCHITECTURE.md#5-common-stack-options).

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `accessControl.extraRuleEntries` | `listOf submodule` | `[ ]` | Additional ordered Authelia `access_control` rule entries (e.g., aggregated from remote hosts) merged ahead of the wildcard fallback. |
| `accessControl.extraRuleEntries.*.rules` | `listOf (attribute set)` | `[ ]` | Cleaned Authelia `access_control.rules` entries in this group. |
| `accessControl.extraRuleEntries.*.rulesOrder` | `signed integer` | `1000` | Ordering priority for this rule group in Authelia's `access_control.rules`. |
| `encryptionKey` | `path` | `None` | Path to a sensitive file (e.g., API key or cert) to be mounted into the container. |
| `imageVersionRedisValkey` | `str` | - | The specific container image tag/version to deploy for redis. |
| `jwtSecret` | `path` | `None` | Path to a sensitive file (e.g., API key or cert) to be mounted into the container. |
| `sessionProvider` | `one of "memory", "redis"` | `"memory"` | Session provider for Authelia (memory or redis) |
| `sessionSecret` | `path` | `None` | Path to a sensitive file (e.g., API key or cert) to be mounted into the container. |
| `settings` | `path or YAML 1.1 value` | `{ }` | Structured configuration settings for Authelia. Serialized to YAML and mounted via `stack-files`. Override with a custom path to supply an external file. <https://github.com/authelia/authelia/blob/master/config.template.yml> |

## OIDC SSO Integration

This stack has built-in support for single sign-on (SSO) authentication using Authelia OIDC.
Enable it in your host's configuration under `hmStacks.authelia.oidc.enable = true`.
For options and group definitions, refer to the [ARCHITECTURE.md OIDC section](../../ARCHITECTURE.md#6-oidc-sso-integration).

