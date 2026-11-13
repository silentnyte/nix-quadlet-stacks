# Pangolin CLI Stack

Official containerized version of the Pangolin CLI tool and VPN client

**Official Documentation & Config Instructions**: <https://github.com/fosrl/cli>

## Example Configuration

*File: `systems/<host>/stacks-vops.nix`*

```nix
hmStacks.pangolin-cli = {
  enable = true;
  imageVersion = "x.y.z"; # Replace with desired version tag
  clientId = config.sops.secrets."pangolin-cli/client_id".path;
  clientSecret = config.sops.secrets."pangolin-cli/client_secret".path;
  pangolinEndpoint = config.sops.secrets."pangolin-cli/pangolin_endpoint".path;
  useHostNetwork = true;
};
```

## Configuration Options

> Common stack options (storage paths, proxy, metrics) are documented in [ARCHITECTURE.md](../../ARCHITECTURE.md#5-common-stack-options).

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `clientId` | `path` | `None` | Path to the Pangolin client ID secret file (CLIENT_ID). |
| `clientSecret` | `path` | `None` | Path to the Pangolin client secret file (CLIENT_SECRET). |
| `pangolinEndpoint` | `path` | `None` | Path to the Pangolin endpoint secret file (PANGOLIN_ENDPOINT). |
| `useHostNetwork` | `bool` | `true` | Whether to use host networking. Required for the VPN client to manage host interfaces. |

