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

## Example Configuration

*File: `systems/<host>/stacks-vops.nix`*

```nix
hmStacks.headscale = {
  enable = true;
  imageVersion = "x.y.z"; # Replace with desired version tag
  acl = {
    enable = false;
    extraGroups = [ ];
    extraRules = [ ];
    extraTagOwners = [ ];
  };
  baseDomain = "ts.example.com";
  bootstrapUsers = [ ];
  dns = {
    extraRecords = {
      "entry-name" = {
        name = "value";
        type = "A";
        value = "value";
      };
    };
    splitNameservers = [ ];
  };
  settings = {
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

> Common stack options (storage paths, proxy, metrics) are documented in [ARCHITECTURE.md](../../ARCHITECTURE.md#5-common-stack-options).

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `acl.enable` | `bool` | `false` | Whether to enable Headscale ACL packet filtering policy. |
| `acl.extraGroups` | `attrsOf listOf str` | `{ }` | Additional Headscale ACL group definitions merged into the policy (e.g. `group:gamers`). |
| `acl.extraRules` | `listOf (attribute set)` | `[ ]` | Additional Headscale ACL rule objects appended to the base policy. |
| `acl.extraTagOwners` | `attrsOf listOf str` | `{ }` | Additional Headscale tag ownership mappings merged into the ACL policy (e.g. `tag:gameserver`). |
| `baseDomain` | `str` | `"ts.example.com"` | Base domain used for MagicDNS. |
| `bootstrapUsers` | `listOf str` | `[ ]` | Headscale usernames to idempotently create on startup (e.g. external guest users not managed via OIDC/LLDAP). |
| `dns.extraRecords` | `listOf submodule` | `[ ]` | Static A/AAAA DNS records injected into Headscale MagicDNS (`dns.extra_records`). |
| `dns.extraRecords.*.name` | `str` | `None` | FQDN for the static MagicDNS record (e.g. `play.example.com`). |
| `dns.extraRecords.*.type` | `one of "A", "AAAA"` | `"A"` | DNS record type (`A` or `AAAA`; Tailscale MagicDNS does not support CNAMEs). |
| `dns.extraRecords.*.value` | `str` | `None` | Target IP address returned for this record. |
| `dns.splitNameservers` | `attrsOf listOf str` | `{ }` | Per-domain split-DNS resolver overrides (`dns.nameservers.split`) so clients route matching domains to Tailscale MagicDNS when `override_local_dns = false`. |
| `settings` | `path or YAML 1.1 value` | `{ }` | Structured configuration settings for Headscale. Serialized to YAML and mounted via `stack-files`. Override with a custom path to supply an external file. <https://headscale.net/configuration/> |
| `stunPort` | `port` | `3478` | The UDP STUN port for NAT traversal. |

## OIDC SSO Integration

This stack has built-in support for single sign-on (SSO) authentication using Authelia OIDC.
Enable it in your host's configuration under `hmStacks.headscale.oidc.enable = true`.
For options and group definitions, refer to the [ARCHITECTURE.md OIDC section](../../ARCHITECTURE.md#6-oidc-sso-integration).

