# Navidrome Stack

Music Server and Streamer

**Official Documentation & Config Instructions**: <https://www.navidrome.org/docs/usage/configuration/options/>

## Overview

This stack is configured using `hmStacks.navidrome` in your host's configurations.
For common configurations (directories, proxy, dashboard integration), see the [template stack README](../template/README.md).

## Example Hub-Side Configuration (`systems/<host>/stacks-vops.nix`)

Add the following code snippet to your machine's configuration to enable and configure the stack:

```nix
hmStacks.navidrome = {
  enable = true;
  imageVersion = "x.y.z"; # Replace with desired version tag
  port = "4533";
};
```

