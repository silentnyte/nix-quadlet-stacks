# Pangolin Newt Stack

Provides lightweight, client-side agent for the Pangolin

**Official Documentation & Config Instructions**: <https://docs.pangolin.net/manage/sites/understanding-sites#newt-site-recommended>

## Example Configuration

*File: `systems/<host>/stacks-vops.nix`*

```nix
hmStacks.pangolin-newt = {
  enable = true;
  imageVersion = "x.y.z"; # Replace with desired version tag
  newtId = config.sops.secrets."pangolin-newt/newt_id".path;
  newtSecret = config.sops.secrets."pangolin-newt/newt_secret".path;
  pangolinEndpoint = config.sops.secrets."pangolin-newt/pangolin_endpoint".path;
};
```

## Configuration Options

> Common stack options (storage paths, proxy, metrics) are documented in [ARCHITECTURE.md](../../ARCHITECTURE.md#5-common-stack-options).

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `newtId` | `path` | `None` | Path to a sensitive file (e.g., API key or cert) to be mounted into the container. |
| `newtSecret` | `path` | `None` | Path to a sensitive file (e.g., API key or cert) to be mounted into the container. |
| `pangolinEndpoint` | `path` | `None` | Path to a sensitive file (e.g., API key or cert) to be mounted into the container. |

