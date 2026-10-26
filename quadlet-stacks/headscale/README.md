# Headscale Stack

An open source, self-hosted implementation of the Tailscale coordination server

**Official Documentation & Config Instructions**: <https://headscale.net/>

## Additional Instructions & Links

### User Management
```bash
# Create a user (namespace)
podman exec -it headscale headscale users create <username>

# List users
podman exec -it headscale headscale users list
```

### Pre-authenticated Keys
```bash
# Generate a reusable authentication key (valid for 24 hours)
podman exec -it headscale headscale preauthkeys create --user <userid> --reusable --expiration 24h
```

### Client Connection
```bash
# Connect a client node to Headscale
sudo tailscale up --login-server https://hs.<domain> --authkey <preauthkey>
```

### Node Management
```bash
# List registered nodes and their assigned Tailscale IPs
podman exec -it headscale headscale nodes list
```

## Overview

This stack is configured using `hmStacks.headscale` in your host's configurations.
For common configurations (directories, proxy, dashboard integration), see the [template stack README](../template/README.md).

## Example Hub-Side Configuration (`systems/<host>/stacks-vops.nix`)

Add the following code snippet to your machine's configuration to enable and configure the stack:

```nix
hmStacks.headscale = {
  enable = true;
  imageVersion = "x.y.z"; # Replace with desired version tag
  acl = {
    enable = false;
  };
  baseDomain = "ts.example.com";
  settingsFile = {
      # settings
    };
  stunPort = 3478;
  oidc = {
    enable = true;
    clientSecret = config.sops.secrets."headscale/oidc_client_secret".path;
    clientSecretHash = config.sops.secrets."headscale/oidc_client_secret_hash".path;
  };
};
```

## Configuration Options

The following options are specific to this stack (in addition to the common options defined in the template):

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `acl.enable` | `bool` | `false` | Whether to enable Headscale ACL packet filtering policy. |
| `baseDomain` | `str` | `"ts.example.com"` | Base domain used for MagicDNS. |
| `settingsFile` | `YAML 1.1 value` | `None` | Structured configuration settings for Headscale. These values are serialized to YAML and provided to the container. <https://headscale.net/configuration/> |
| `stunPort` | `port` | `3478` | The UDP STUN port for NAT traversal. |

## OIDC SSO Integration

This stack has built-in support for single sign-on (SSO) authentication using Authelia OIDC.
Enable it in your host's configuration under `hmStacks.headscale.oidc.enable = true`.
For options and group definitions, refer to the [OIDC template section](../template/README.md#oidc-configuration).

