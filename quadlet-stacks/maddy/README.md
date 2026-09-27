# Maddy Stack

Composable all-in-one mail server

**Official Documentation & Config Instructions**: <https://maddy.email/docker/>

## Overview

This stack is configured using `hmStacks.maddy` in your host's configurations.
For common configurations (directories, proxy, dashboard integration), see the [template stack README](../template/README.md).

## Example Hub-Side Configuration (`systems/<host>/stacks-vops.nix`)

Add the following code snippet to your machine's configuration to enable and configure the stack:

```nix
hmStacks.maddy = {
  enable = true;
  imageVersion = "x.y.z"; # Replace with desired version tag
  hostname = "mx.example.com";
  primaryDomain = "example.com";
  publishPorts = [ ];
  tlsCert = config.sops.secrets."maddy/tls_cert".path;
  tlsKey = config.sops.secrets."maddy/tls_key".path;
};
```

## Configuration Options

The following options are specific to this stack (in addition to the common options defined in the template):

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `hostname` | `str` | `"mx.example.com"` | Mail server hostname for Maddy (MADDY_HOSTNAME). |
| `primaryDomain` | `str` | `"example.com"` | Primary email domain for Maddy (MADDY_DOMAIN). |
| `publishPorts` | `listOf str` | `[ "25:25" "143:143" "465:465" "587:587" "993:993" ]` | Port mappings to publish for Maddy mail services (SMTP, IMAP, SMTPS, IMAPS). |
| `tlsCert` | `null or path` | `null` | Path to fullchain TLS certificate file to mount into /data/tls/fullchain.pem. |
| `tlsKey` | `null or path` | `null` | Path to TLS private key file to mount into /data/tls/privkey.pem. |

