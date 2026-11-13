# Navidrome Stack

Music Server and Streamer

**Official Documentation & Config Instructions**: <https://www.navidrome.org/docs/usage/configuration/options/>

## Example Configuration

*File: `systems/<host>/stacks-vops.nix`*

```nix
hmStacks.navidrome = {
  enable = true;
  imageVersion = "x.y.z"; # Replace with desired version tag
};
```

## Configuration Options

> Common stack options (storage paths, proxy, metrics) are documented in [ARCHITECTURE.md](../../ARCHITECTURE.md#5-common-stack-options).

