# Immich Stack

Manages, organizes, and backs up photos

**Official Documentation & Config Instructions**: <https://immich.app/docs/>

## Example Configuration

*File: `systems/<host>/stacks-vops.nix`*

```nix
hmStacks.immich = {
  enable = true;
  imageVersion = "x.y.z"; # Replace with desired version tag
  dbPassword = config.sops.secrets."immich/db_password".path;
  imageVersionDb = "x.y.z"; # Replace with desired version tag
  imageVersionRedisValkey = "x.y.z"; # Replace with desired version tag
  machineLearning = {
    backend = "cpu";
    devices = [ ];
    enable = true;
    extraEnv = {
        # settings
      };
  };
  mlOnly = false;
  settings = {
      # settings
    };
  oidc = {
    enable = true;
    clientSecret = config.sops.secrets."immich/oidc_client_secret".path;
    clientSecretHash = config.sops.secrets."immich/oidc_client_secret_hash".path;
  };
};
```

## Configuration Options

> Common stack options (storage paths, proxy, metrics) are documented in [ARCHITECTURE.md](../../ARCHITECTURE.md#5-common-stack-options).

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `dbPassword` | `null or path` | `null` | Path to the sops-managed PostgreSQL password file. Required unless `mlOnly` is enabled. |
| `imageVersionDb` | `str` | - | The specific container image tag/version to deploy for database. |
| `imageVersionRedisValkey` | `str` | - | The specific container image tag/version to deploy for redis. |
| `machineLearning.backend` | `one of "cpu", "cuda", "openvino", "rocm", "armnn", "rknn"` | `"cpu"` | Hardware acceleration image variant for `immich-machine-learning` (`cpu`, `cuda`, `openvino`, `rocm`, `armnn`, or `rknn`). |
| `machineLearning.devices` | `listOf str` | `[ ]` | List of host GPU/accelerator devices to pass to `immich-machine-learning` (e.g., `/dev/dri:/dev/dri`, `nvidia.com/gpu=all`, `/dev/kfd`). |
| `machineLearning.enable` | `bool` | `true` | Whether to deploy the local `immich-machine-learning` container. Set to `false` when using a remote ML instance (e.g., via `settings.machineLearning.urls`). |
| `machineLearning.extraEnv` | `attrsOf str` | `{ }` | Extra environment variables to pass to the `immich-machine-learning` container. |
| `mlOnly` | `bool` | `false` | Whether to enable machine-learning-only mode (deploys only the standalone `immich-machine-learning` container without server, database, or Redis). |
| `settings` | `path or JSON value` | `{ }` | Structured configuration settings for Immich. Serialized to JSON, rendered at startup via gomplate, and mounted via `stack-files`. Override with a custom path to supply an external template file. <https://docs.immich.app/install/config-file> |

## OIDC SSO Integration

This stack has built-in support for single sign-on (SSO) authentication using Authelia OIDC.
Enable it in your host's configuration under `hmStacks.immich.oidc.enable = true`.
For options and group definitions, refer to the [ARCHITECTURE.md OIDC section](../../ARCHITECTURE.md#6-oidc-sso-integration).

