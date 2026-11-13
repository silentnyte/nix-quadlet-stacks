# Maddy Stack

Composable all-in-one mail server

**Official Documentation & Config Instructions**: <https://maddy.email/docker/>

## Example Configuration

*File: `systems/<host>/stacks-vops.nix`*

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

> Common stack options (storage paths, proxy, metrics) are documented in [ARCHITECTURE.md](../../ARCHITECTURE.md#5-common-stack-options).

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `hostname` | `str` | `"mx.example.com"` | Mail server hostname for Maddy (MADDY_HOSTNAME). |
| `primaryDomain` | `str` | `"example.com"` | Primary email domain for Maddy (MADDY_DOMAIN). |
| `publishPorts` | `listOf str` | `[ "25:25" "143:143" "465:465" "587:587" "993:993" ]` | Port mappings to publish for Maddy mail services (SMTP, IMAP, SMTPS, IMAPS). |
| `tlsCert` | `null or path` | `null` | Path to fullchain TLS certificate file to mount into /data/tls/fullchain.pem. |
| `tlsKey` | `null or path` | `null` | Path to TLS private key file to mount into /data/tls/privkey.pem. |

