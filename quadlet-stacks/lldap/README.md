# LLDAP Stack

Provides lightweight LDAP user directory services

**Official Documentation & Config Instructions**: <https://github.com/lldap/lldap#about>

## Additional Instructions & Links

### Declarative Provisioning
For detailed instructions on declaratively managing users, groups, schemas, and multi-user sops secrets, refer to the [LLDAP Provisioning Guide](./PROVISION.md).

## Overview

This stack is configured using `hmStacks.lldap` in your host's configurations.
For common configurations (directories, proxy, dashboard integration), see the [template stack README](../template/README.md).

## Example Hub-Side Configuration (`systems/<host>/stacks-vops.nix`)

Add the following code snippet to your machine's configuration to enable and configure the stack:

```nix
hmStacks.lldap = {
  enable = true;
  imageVersion = "x.y.z"; # Replace with desired version tag
  adminPassword = config.sops.secrets."lldap/admin_password".path;
  baseDn = "value";
  forceLdapUserPassReset = "false";
  forceUpdatePrivateKey = "false";
  jwtSecret = config.sops.secrets."lldap/jwt_secret".path;
  keySeed = config.sops.secrets."lldap/key_seed".path;
  settingsFile = {
    # settings
  };
};
```

## Configuration Options

The following options are specific to this stack (in addition to the common options defined in the template):

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `adminPassword` | `path` | `None` | Path to a sensitive file (e.g., API key or cert) to be mounted into the container. |
| `baseDn` | `str` | `if systemInfo ? domain then concatStringsSep "," (map (p: "DC=${p}") (splitString "." systemInfo.domain)) else "DC=example,DC=com"` | The base Distinguished Name for LDAP. |
| `forceLdapUserPassReset` | `str` | `"false"` | Whether to force resetting the LDAP user passwords to bootstrap values on startup. |
| `forceUpdatePrivateKey` | `str` | `"false"` | Whether to force update the private key on startup. |
| `jwtSecret` | `path` | `None` | Path to a sensitive file (e.g., API key or cert) to be mounted into the container. |
| `keySeed` | `path` | `None` | Path to a sensitive file (e.g., API key or cert) to be mounted into the container. |
| `settingsFile` | `yaml settings` | `{}` | Structured configuration settings for ${stackMeta.displayName}. These values are serialized to TOML and provided to the container. <https://github.com/lldap/lldap#client-configuration> |

