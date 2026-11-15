{
  config,
  lib,
  pkgs,
  ...
}:
with lib; let
  stack = "lldap";
  cfg = config.hmStacks.${stack};

  json = pkgs.formats.json {};

  customAttrsType = types.oneOf [
    types.str
    types.int
    types.bool
  ];

  schemaType = types.attrsOf (
    types.submodule (
      {name, ...}: {
        options = {
          name = mkOption {
            type = types.strMatching "^[a-zA-Z0-9-]+$";
            description = "Name of field, case insensitve - you should use lowercase";
            default = name;
            defaultText = literalExpression ''<name>'';
          };
          attributeType = mkOption {
            type = types.enum [
              "STRING"
              "INTEGER"
              "JPGEG"
              "DATE_TIME"
            ];
            description = "Type of the attribute";
          };
          isEditable = mkOption {
            type = types.bool;
            default = false;
            description = "Whether the attribute is editable by users";
          };
          isList = mkOption {
            type = types.bool;
            default = false;
            description = "Whether the attribute can have multiple values";
          };
          isVisible = mkOption {
            type = types.bool;
            default = true;
            description = "Whether the attribute is visible by users";
          };
        };
      }
    )
  );

  mkUserPasswordSecret = userId: srcPath: let
    dstPath = "/run/secrets/users/${userId}_pw";
  in
    if srcPath == null
    then {
      volume = [];
      dstPath = null;
    }
    else {
      volume = ["${srcPath}:${dstPath}:ro"];
      inherit dstPath;
    };

  userPasswordFiles =
    cfg.bootstrap.users
    |> attrValues
    |> map (u: nameValuePair u.id (mkUserPasswordSecret u.id (u.password_file or null)))
    |> listToAttrs
    |> filterAttrs (_: v: v.dstPath != null);

  userConfigsDir = "/bootstrap/user-configs";
  groupConfigsDir = "/bootstrap/group-configs";
  userSchemasDir = "/bootstrap/user-schemas";
  groupSchemasDir = "/bootstrap/group-schemas";

  activeGroupNames = map (g: g.name) (attrValues cfg.bootstrap.groups);

  finalUserVolumes =
    cfg.bootstrap.users
    |> attrValues
    |> map (
      u:
        filterAttrs (_: v: v != null) (
          u
          // {
            password_file = userPasswordFiles.${u.id}.dstPath or null;
          }
          // optionalAttrs (u ? groups) {
            groups = filter (g: elem g activeGroupNames) u.groups;
          }
        )
    )
    |> map (u: "${json.generate "${u.id}.json" u}:${userConfigsDir}/${u.id}.json:ro");

  finalGroupVolumes =
    cfg.bootstrap.groups
    |> attrValues
    |> map (g: "${json.generate "${g.name}.json" g}:${groupConfigsDir}/${g.name}.json:ro");

  finalUserSchemaVolumes = "${json.generate "user_schemas.json" (attrValues cfg.bootstrap.userSchemas)}:${userSchemasDir}/user_schemas.json:ro";
  finalGroupSchemaVolumes = "${json.generate "group_schemas.json" (attrValues cfg.bootstrap.groupSchemas)}:${groupSchemasDir}/group_schemas.json:ro";

  provisionBootstrapWrapperScript = pkgs.callPackage ./provision-bootstrap-wrapper.nix {
    inherit cfg userConfigsDir groupConfigsDir userSchemasDir groupSchemasDir;
  };
in {
  options.hmStacks.${stack} = {
    bootstrap = {
      cleanUp = mkOption {
        type = types.bool;
        default = false;
        description = ''
          Whether to delete groups and users not specified in the config, also remove users from groups that they do not belong to
        '';
      };
      users = mkOption {
        type = types.attrsOf (
          types.submodule (
            {name, ...}: {
              freeformType = types.attrsOf customAttrsType;
              options = {
                id = mkOption {
                  type = types.str;
                  description = "ID of the user. Defaults to the name of the attribute.";
                  default = name;
                  defaultText = literalExpression ''<name>'';
                };
                email = mkOption {
                  type = types.str;
                  description = "E-Mail of the user";
                };
                password_file = mkOption {
                  type = types.nullOr types.path;
                  default = null;
                  description = "Path to the file containing the user password";
                };
                displayName = mkOption {
                  type = types.nullOr types.str;
                  default = null;
                  description = "Display name of the user";
                };
                firstName = mkOption {
                  type = types.nullOr types.str;
                  default = null;
                  description = "First name of the user";
                };
                lastName = mkOption {
                  type = types.nullOr types.str;
                  default = null;
                  description = "Last name of the user";
                };
                avatar_url = mkOption {
                  type = types.nullOr types.str;
                  default = null;
                  description = "Must be a valid URL to jpeg file. (ignored if `gravatar_avatar` specified)";
                };
                gravatar_avatar = mkOption {
                  type = types.bool;
                  default = false;
                  description = "the script will try to get an avatar from [gravatar]<https://gravatar.com/> by previously specified email";
                };
                groups = mkOption {
                  type = types.listOf types.str;
                  default = [];
                  description = "An array of groups the user will be a member of (all the groups must be specified in the `bootstrap.groups` option)";
                };
                sshpubkey = mkOption {
                  type = types.nullOr (types.listOf types.str);
                  default = null;
                  description = ''
                    List of SSH public keys exposed as the LDAP `sshpubkey` attribute.
                    Serialized as a JSON array in the per-user bootstrap config file when non-null.
                  '';
                };
              };
            }
          )
        );
        default = {};
        description = ''
          LLDAP users that will be provisioned at startup.
          You can also specify custom attributes for the user, if they are defined in the `useSchemas` option.

          <https://github.com/lldap/lldap/blob/main/example_configs/bootstrap/bootstrap.md#user-config-file-example>
        '';
      };
      groups = mkOption {
        type = types.attrsOf (
          types.submodule (
            {name, ...}: {
              freeformType = types.attrsOf customAttrsType;
              options = {
                name = mkOption {
                  type = types.str;
                  description = "Name of the group. Defaults to the name of the attribute.";
                  default = name;
                  defaultText = literalExpression ''<name>'';
                };
              };
            }
          )
        );
        default = {};
        description = ''
          Groups that will be created.
          Besides the name, you can also specify custom attributes for the group, if they are defined in the `groupSchemas` option.

          <https://github.com/lldap/lldap/blob/main/example_configs/bootstrap/bootstrap.md#group-config-file-example>
        '';
      };
      userSchemas = mkOption {
        type = schemaType;
        default = {};
        description = ''
          User schema. Can be used to create custom user attributes.
        '';
      };
      groupSchemas = mkOption {
        type = schemaType;
        default = {};
        description = ''
          Group schemas. Can be used to create custom group attributes.
        '';
      };
    };
  };

  config = mkIf cfg.enable {
    # Auto-register the sshpubkey custom schema when any bootstrapped user provides SSH keys
    hmStacks.${stack}.bootstrap.userSchemas.sshpubkey = mkIf (any (u: u.sshpubkey != null) (attrValues cfg.bootstrap.users)) (mkDefault {
      attributeType = "STRING";
      isList = true;
      isVisible = true;
      isEditable = false;
    });

    virtualisation.quadlet.containers.${stack} = {
      containerConfig = {
        volumes =
          (builtins.concatLists (map (s: s.volume) (attrValues userPasswordFiles)))
          ++ flatten [
            finalUserVolumes
            finalGroupVolumes
            finalUserSchemaVolumes
            finalGroupSchemaVolumes
            "${provisionBootstrapWrapperScript}:/app/bootstrap_wrapper.sh:ro"
          ];
      };

      serviceConfig = {
        ExecStartPost = [
          "-${pkgs.podman}/bin/podman exec ${stack} /app/bootstrap_wrapper.sh"
        ];
      };
    };
  };
}
