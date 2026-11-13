# WireGuard Stack

Fast, modern, secure VPN tunnel

**Official Documentation & Config Instructions**: <https://docs.procustodibus.com/guide/wireguard/container/#docker-compose>

## Example Configuration

*File: `systems/<host>/stacks-vops.nix`*

```nix
hmStacks.wireguard = {
  enable = true;
  imageVersion = "x.y.z"; # Replace with desired version tag
  port = "51820";
  peers = {
    "entry-name" = {
      allowedIPs = "value";
      endpoint = "value";
      persistentKeepalive = 25;
      publicKey = "value";
    };
  };
  privateKeyFile = config.sops.secrets."wireguard/private_key_file".path;
  routes = [ ];
  wgAddress = "value";
};
```

## Configuration Options

> Common stack options (storage paths, proxy, metrics) are documented in [ARCHITECTURE.md](../../ARCHITECTURE.md#5-common-stack-options).

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `peers` | `listOf submodule` | `[ ]` | List of WireGuard peers. |
| `peers.*.allowedIPs` | `str` | `None` |  |
| `peers.*.endpoint` | `null or str` | `null` |  |
| `peers.*.persistentKeepalive` | `null or signed integer` | `null` |  |
| `peers.*.publicKey` | `str` | `None` |  |
| `privateKeyFile` | `path` | `None` | Path to the sops-managed secret file containing the WireGuard private key. |
| `routes` | `listOf str` | `[ ]` | List of remote destination subnets to route through this WireGuard container (e.g. ['10.0.100.0/24']). These will be added as static routes to the Podman bridge network. |
| `wgAddress` | `str` | `None` | The WireGuard interface IP address (e.g. 192.0.2.1/32). |

