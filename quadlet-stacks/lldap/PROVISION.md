# LLDAP Provisioning Guide

This guide details the declarative user and group provisioning system in the LLDAP stack, including integration with Authelia OIDC and multi-user SOPS secrets.

---

## Files

| File | Purpose |
|---|---|
| `default.nix` | Stack options and container definition |
| `settings-config.nix` | Generates `lldap_config.toml` from `cfg` |
| `provision-users.nix` | `bootstrap.*` options + provisioning logic |
| `provision-bootstrap-wrapper.nix` | Shell script wrapper for `lldap`'s `bootstrap.sh` |

---

## Bootstrap System

LLDAP supports declarative user and group provisioning at startup via `hmStacks.lldap.bootstrap`. The stack runs `bootstrap.sh` via `ExecStartPost` after the container starts.

### `bootstrap.users`

Each entry maps to a JSON config file volume-mounted into `/bootstrap/user-configs/`. User passwords are injected as read-only secret file mounts at `/run/secrets/users/<id>_pw`.

```nix
hmStacks.lldap.bootstrap.users = {
  alice = {
    id          = "alice";          # defaults to attrset key
    email       = "alice@example.com";
    displayName = "Alice";
    firstName   = "Alice";
    lastName    = "Smith";
    password_file = config.sops.secrets."users/alice/password".path;
    groups      = [ "myapp_user" ];
  };
};
```

### `bootstrap.groups`

Each entry creates a group if it does not already exist.

```nix
hmStacks.lldap.bootstrap.groups = {
  myapp_admin = {};
  myapp_user  = {};
};
```

### `bootstrap.cleanUp`

When `true`, deletes users, groups, and group memberships not defined in the config. Defaults to `false`.

### `bootstrap.userSchemas` / `bootstrap.groupSchemas`

Define custom LDAP attributes on users or groups. Each schema entry must have:
- `attributeType`: one of `STRING`, `INTEGER`, `JPEG`, `DATE_TIME`
- `isEditable`, `isList`, `isVisible`: booleans (all default `false`/`true`)

---

## Hub-Side Wiring (`stacks-<user>.nix`)

### Pattern: Populating `bootstrap.users` from `usersInfo`

The user registry in `system-users.nix` is the **single source of truth** for all LDAP user identities. In `stacks-vops.nix`, the `bootstrap.users` attrset is derived from it automatically:

```nix
hmStacks.lldap = {
  enable       = true;
  imageVersion = "2026-03-04-alpine-rootless";
  adminPassword = config.sops.secrets."lldap/admin_password".path;
  jwtSecret     = config.sops.secrets."lldap/jwt_secret".path;
  keySeed       = config.sops.secrets."lldap/key_seed".path;
  bootstrap = {
    cleanUp = true;
    users = let
      ldapUsers = lib.filterAttrs (name: u: builtins.hasAttr "ldap" u) usersInfo;
    in
      lib.mapAttrs (username: user: {
        id          = username;
        inherit (user) email displayName firstName lastName;
        password_file = config.sops.secrets.${user.ldap.password_secret_key}.path;
        groups        = user.ldap.groups;
      })
      ldapUsers;
  };
};
```

`usersInfo` is the full user registry passed in as `specialArgs`. Only users that have an `ldap` attribute are provisioned.

### Pattern: `modules.sops.extraSopsFiles` for Multi-User Passwords

Each LDAP user's password is stored in a **separate per-user sops file** (`secrets-<username>.yaml`) rather than the main `secrets.yaml`. This keeps the main secrets file small and avoids re-encrypting it when a user's password changes.

The `modules.sops` hub module automatically loads:
- `.secrets/secrets.yaml` (always — the default file)
- `.secrets/systems/secrets-<host>.yaml` (if it exists)
- `.secrets/home/secrets-<username>.yaml` (if it exists, for the running user)

For **other users' password files** (not the current runner), you must load them explicitly via `modules.sops.extraSopsFiles`:

```nix
# stacks-vops.nix
modules.sops.extraSopsFiles = let
  # Load LDAP user password files for every user OTHER than the current runner
  extraLdapUsers =
    lib.filterAttrs (
      name: u:
        builtins.hasAttr "ldap" u
        && lib.hasPrefix "users/" u.ldap.password_secret_key
        && name != hmUser.userName
    )
    usersInfo;
in
  lib.mapAttrsToList (name: _: ../../.secrets/home/secrets-${name}.yaml) extraLdapUsers;
```

This makes `config.sops.secrets."users/<name>/password".path` available for each user, which is then passed into `bootstrap.users.<name>.password_file`.

### OIDC Group Bootstrap

When a stack registers an OIDC client and defines groups (e.g. `myapp_admin`, `myapp_user`), it uses `hmStacks.lldap.bootstrap.groups` to create those groups declaratively:

```nix
# Inside oidc.nix of the stack
hmStacks.lldap.bootstrap.groups = mkIf config.hmStacks.lldap.enable {
  ${cfg.oidc.groups.admin} = {};
  ${cfg.oidc.groups.user}  = {};
};
```

This is the standard pattern used in all `oidc.nix` files across this repo.

---

## Assertion Helper

The hub's `lib/default.nix` provides `lib.myLib.assertLldapGroups` which validates that every group referenced in `bootstrap.users` is also defined in `bootstrap.groups` (or is a built-in LLDAP group). Enable it in `stacks-<user>.nix` as an assertion when `cleanUp = true` is active:

```nix
assertions = [
  (lib.myLib.assertLldapGroups {
    users  = config.hmStacks.lldap.bootstrap.users;
    groups = config.hmStacks.lldap.bootstrap.groups;
  })
];
```
