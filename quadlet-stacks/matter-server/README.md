# Matter Server Stack

Matter Controller and server implementation in JavaScript

**Official Documentation & Config Instructions**: <https://github.com/matter-js/matterjs-server>

## Example Configuration

*File: `systems/<host>/stacks-vops.nix`*

```nix
hmStacks.matter-server = {
  enable = true;
  imageVersion = "x.y.z"; # Replace with desired version tag
  bleProxy = false;
  enableTestNetDcl = false;
  listenAddress = "value";
  matterPort = 5540;
  primaryInterface = "value";
};
```

## Configuration Options

> Common stack options (storage paths, proxy, metrics) are documented in [ARCHITECTURE.md](../../ARCHITECTURE.md#5-common-stack-options).

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `bleProxy` | `bool` | `false` | Expose /ble WebSocket endpoint for remote BLE proxy clients such as ESPHome Bluetooth Proxies (BLE_PROXY). |
| `enableTestNetDcl` | `bool` | `false` | Enable test-net DCL certificates additionally to Production DCL (ENABLE_TEST_NET_DCL). Required for commissioning DIY, ESP32, or development Matter devices. |
| `listenAddress` | `null or str` | `null` | IP address(es) to bind the WebSocket server (LISTEN_ADDRESS). |
| `matterPort` | `port` | `5540` | The UDP port used for Matter device communication. |
| `primaryInterface` | `null or str` | `null` | Primary network interface for mDNS discovery (PRIMARY_INTERFACE). Prevents mDNS packet routing issues across multiple host network interfaces. |

