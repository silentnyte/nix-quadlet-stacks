# Matter Server Stack

Matter Controller and server implementation in JavaScript

**Official Documentation & Config Instructions**: <https://github.com/matter-js/matterjs-server>

## Example Configuration

*File: `systems/<host>/stacks-vops.nix`*

```nix
hmStacks.matter-server = {
  enable = true;
  imageVersion = "x.y.z"; # Replace with desired version tag
  enableBluetooth = false;
  matterPort = 5540;
};
```

## Configuration Options

> Common stack options (storage paths, proxy, metrics) are documented in the [template stack README](../template/README.md).

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `enableBluetooth` | `bool` | `false` | Whether to mount the host system D-Bus socket for Bluetooth/BLE Matter commissioning. |
| `matterPort` | `port` | `5540` | The UDP port used for Matter device communication. |

