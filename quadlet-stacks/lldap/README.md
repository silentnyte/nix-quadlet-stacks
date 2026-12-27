# LLDAP Stack

Provides lightweight LDAP user directory services

**Official Documentation & Config Instructions**: <https://github.com/lldap/lldap#about>

## Additional Instructions & Links

### Declarative Provisioning
For detailed instructions on declaratively managing users, groups, schemas, and multi-user sops secrets, refer to the [LLDAP Provisioning Guide](./PROVISION.md).

## Example Configuration

*File: `systems/<host>/stacks-vops.nix`*

```nix
hmStacks.lldap = {
  enable = true;
  imageVersion = "x.y.z"; # Replace with desired version tag
  adminPassword = config.sops.secrets."lldap/admin_password".path;
  adminUser = {
    displayName = "value";
    email = "admin@example.com";
    userName = "admin";
  };
  baseDn = "DC=example,DC=com";
  bootstrap = {
    cleanUp = false;
    groupSchemas = {
      "entry-name" = {
        attributeType = "value";
        isEditable = false;
        isList = false;
        isVisible = true;
        name = "value";
      };
    };
    groups = {
      "entry-name" = {
        name = "value";
      };
    };
    userSchemas = {
      "entry-name" = {
        attributeType = "value";
        isEditable = false;
        isList = false;
        isVisible = true;
        name = "value";
      };
    };
    users = {
      "entry-name" = {
        avatar_url = "value";
        displayName = "value";
        email = "value";
        firstName = "value";
        gravatar_avatar = false;
        groups = [ ];
        id = "value";
        lastName = "value";
        password_file = config.sops.secrets."lldap/password_file".path;
        sshpubkey = [ ];
      };
    };
  };
  forceLdapUserPassReset = "false";
  forceUpdatePrivateKey = "false";
  jwtSecret = config.sops.secrets."lldap/jwt_secret".path;
  keySeed = config.sops.secrets."lldap/key_seed".path;
  settings = {
      # settings
    };
};
```

## Configuration Options

> Common stack options (storage paths, proxy, metrics) are documented in [ARCHITECTURE.md](../../ARCHITECTURE.md#5-common-stack-options).

| Option | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `adminPassword` | `path` | `None` | Path to a sensitive file (e.g., API key or cert) to be mounted into the container. |
| `adminUser.displayName` | `null or str` | `null` | Optional human-readable display name. |
| `adminUser.email` | `str` | `"admin@example.com"` | Email address for account setup, notifications, or TLS certificates. |
| `adminUser.userName` | `str` | `"admin"` | Login username. |
| `baseDn` | `str` | `"DC=example,DC=com"` | The base Distinguished Name for LDAP. |
| `bootstrap.cleanUp` | `bool` | `false` | Whether to delete groups and users not specified in the config, also remove users from groups that they do not belong to |
| `bootstrap.groupSchemas` | `attrsOf submodule` | `{ }` | Group schemas. Can be used to create custom group attributes. |
| `bootstrap.groupSchemas.<name>.attributeType` | `one of "STRING", "INTEGER", "JPGEG", "DATE_TIME"` | `None` | Type of the attribute |
| `bootstrap.groupSchemas.<name>.isEditable` | `bool` | `false` | Whether the attribute is editable by users |
| `bootstrap.groupSchemas.<name>.isList` | `bool` | `false` | Whether the attribute can have multiple values |
| `bootstrap.groupSchemas.<name>.isVisible` | `bool` | `true` | Whether the attribute is visible by users |
| `bootstrap.groupSchemas.<name>.name` | `str matching the pattern ^[a-zA-Z0-9-]+$` | `<name>` | Name of field, case insensitve - you should use lowercase |
| `bootstrap.groups` | `attrsOf submodule` | `{ }` | Groups that will be created. Besides the name, you can also specify custom attributes for the group, if they are defined in the `groupSchemas` option. <https://github.com/lldap/lldap/blob/main/example_configs/bootstrap/bootstrap.md#group-config-file-example> |
| `bootstrap.groups.<name>.name` | `str` | `<name>` | Name of the group. Defaults to the name of the attribute. |
| `bootstrap.userSchemas` | `attrsOf submodule` | `{ }` | User schema. Can be used to create custom user attributes. |
| `bootstrap.userSchemas.<name>.attributeType` | `one of "STRING", "INTEGER", "JPGEG", "DATE_TIME"` | `None` | Type of the attribute |
| `bootstrap.userSchemas.<name>.isEditable` | `bool` | `false` | Whether the attribute is editable by users |
| `bootstrap.userSchemas.<name>.isList` | `bool` | `false` | Whether the attribute can have multiple values |
| `bootstrap.userSchemas.<name>.isVisible` | `bool` | `true` | Whether the attribute is visible by users |
| `bootstrap.userSchemas.<name>.name` | `str matching the pattern ^[a-zA-Z0-9-]+$` | `<name>` | Name of field, case insensitve - you should use lowercase |
| `bootstrap.users` | `attrsOf submodule` | `{ }` | LLDAP users that will be provisioned at startup. You can also specify custom attributes for the user, if they are defined in the `useSchemas` option. <https://github.com/lldap/lldap/blob/main/example_configs/bootstrap/bootstrap.md#user-config-file-example> |
| `bootstrap.users.<name>.avatar_url` | `null or str` | `null` | Must be a valid URL to jpeg file. (ignored if `gravatar_avatar` specified) |
| `bootstrap.users.<name>.displayName` | `null or str` | `null` | Display name of the user |
| `bootstrap.users.<name>.email` | `str` | `None` | E-Mail of the user |
| `bootstrap.users.<name>.firstName` | `null or str` | `null` | First name of the user |
| `bootstrap.users.<name>.gravatar_avatar` | `bool` | `false` | the script will try to get an avatar from [gravatar]<https://gravatar.com/> by previously specified email |
| `bootstrap.users.<name>.groups` | `listOf str` | `[ ]` | An array of groups the user will be a member of (all the groups must be specified in the `bootstrap.groups` option) |
| `bootstrap.users.<name>.id` | `str` | `<name>` | ID of the user. Defaults to the name of the attribute. |
| `bootstrap.users.<name>.lastName` | `null or str` | `null` | Last name of the user |
| `bootstrap.users.<name>.password_file` | `null or path` | `null` | Path to the file containing the user password |
| `bootstrap.users.<name>.sshpubkey` | `null or (listOf str)` | `null` | List of SSH public keys exposed as the LDAP `sshpubkey` attribute. Serialized as a JSON array in the per-user bootstrap config file when non-null. |
| `forceLdapUserPassReset` | `str` | `"false"` | Whether to force resetting the LDAP user passwords to bootstrap values on startup. |
| `forceUpdatePrivateKey` | `str` | `"false"` | Whether to force update the private key on startup. |
| `jwtSecret` | `path` | `None` | Path to a sensitive file (e.g., API key or cert) to be mounted into the container. |
| `keySeed` | `path` | `None` | Path to a sensitive file (e.g., API key or cert) to be mounted into the container. |
| `settings` | `path or TOML value` | `{ }` | Structured configuration settings for LLDAP. Serialized to TOML and mounted via `stack-files`. Override with a custom path to supply an external file. <https://github.com/lldap/lldap#client-configuration> |

