# ==============================================================================
# STACK-SECRETS CONTRACT
# ------------------------------------------------------------------------------
# Input:  virtualisation.quadlet.containers.<name>.stack-secrets = {
#           "<secret_name>" = { source = <path>; type = "file" | "env"; ... };
#         }
# Output: Native Podman secrets configuration:
#         - Pattern A (type = "file"): containerConfig.secrets = [ "name,target=/run/secrets/name" ]
#         - Pattern B (type = "env"):  containerConfig.environments.<target> = "secret:name"
#         - Pre-creation: ExecStartPre script runs `podman secret create` safely before boot.
# See ARCHITECTURE.md for complete mapping and mechanics.
# ==============================================================================
{
  config,
  lib,
  pkgs,
  ...
}:
with lib; let
  systemConfig = config;
in {
  # Extend quadlet container options with common extensions
  options.virtualisation.quadlet.containers = mkOption {
    type = types.attrsOf (
      types.submodule (
        {
          name,
          config,
          ...
        }: let
          cfg = config.stack-secrets;
        in {
          options = {
            stack-secrets = mkOption {
              type = types.attrsOf (types.submodule {
                options = {
                  source = mkOption {
                    type = types.str;
                    description = "Path to the secret source file (e.g. Sops secret path)";
                  };
                  target = mkOption {
                    type = types.nullOr types.str;
                    default = null;
                    description = "Target environment variable name (if type=env) or custom mount path";
                  };
                  type = mkOption {
                    type = types.enum ["env" "file"];
                    default = "file";
                    description = "How to expose the secret to the container";
                  };
                  uid = mkOption {
                    type = types.nullOr types.str;
                    default = toString systemConfig.hmStacks.common.uid;
                    description = "UID to own the secret file (for file type; defaults to `hmStacks.common.uid`)";
                  };
                  gid = mkOption {
                    type = types.nullOr types.str;
                    default = toString systemConfig.hmStacks.common.gid;
                    description = "GID to own the secret file (for file type; defaults to `hmStacks.common.gid`)";
                  };
                  mode = mkOption {
                    type = types.nullOr types.str;
                    default = "0400";
                    description = "File permissions mode (e.g. 0400)";
                  };
                };
              });
              default = {};
              description = ''
                Declarative definitions for Podman secrets that map natively to Quadlet.
                - Pattern A (type="file"): Mounts to `/run/secrets/<name>` via Quadlet `Secret=`.
                - Pattern B (type="env"): Injects via `Environment=<TARGET>=secret:<name>`.
                Automatically creates secrets via `podman secret create` in ExecStartPre.
              '';
            };
          };

          # Auto-configuration
          config = mkMerge [
            # Auto-configuration for Podman Secrets lifecycle
            (mkIf (cfg != {}) {
              containerConfig.secrets =
                mapAttrsToList (
                  k: v: let
                    secretName = "${name}_${k}";

                    hasTarget = v.target != null && v.target != "";
                    targetVal =
                      if hasTarget
                      then v.target
                      else "/run/secrets/${k}";

                    validation =
                      if v.type == "env" && !hasTarget
                      then throw "stack-secrets '${k}' in container '${name}': missing target for type 'env'"
                      else if v.type == "file" && !(hasPrefix "/" targetVal)
                      then throw "stack-secrets '${k}' in container '${name}': mount target '${targetVal}' must be an absolute path starting with '/'. (Did you forget type=\"env\"?)"
                      else true;

                    opts = [
                      secretName
                      (optionalString (v.type != "file") "type=${v.type}")
                      (optionalString (v.type == "file" && v.mode != null) "mode=${v.mode}")
                      (optionalString (v.type == "file" && v.uid != null) "uid=${v.uid}")
                      (optionalString (v.type == "file" && v.gid != null) "gid=${v.gid}")
                      "target=${targetVal}"
                    ];
                  in
                    if validation
                    then concatStringsSep "," (filter (s: s != "") opts)
                    else ""
                )
                cfg;

              # Why flock is used here:
              # When systemd boots up or restarts multiple Quadlet service units in parallel,
              # each container's ExecStartPre attempts to run `podman secret create --replace`.
              # Podman's internal secret store database (located under ~/.local/share/containers/storage)
              # is not designed for concurrent write operations from separate processes. Without locking,
              # parallel calls to `podman secret` will fail with file/database lock acquisition errors,
              # causing some container services to fail to start.
              #
              # We use `flock` on a user-specific lockfile ($XDG_RUNTIME_DIR/podman-secret.lock) to serialize
              # secret creation pre-start tasks across all containers belonging to the same rootless user.
              serviceConfig.ExecStartPre = [
                "${pkgs.writeShellScript "create-secrets-${name}" ''
                  ${concatStringsSep "\n" (mapAttrsToList (k: v: ''
                      ${pkgs.util-linux}/bin/flock "''${XDG_RUNTIME_DIR:-/run/user/$(${pkgs.coreutils}/bin/id -u)}/podman-secret.lock" ${pkgs.podman}/bin/podman secret create --replace ${name}_${k} "${v.source}"
                    '')
                    cfg)}
                ''}"
              ];
            })
          ];
        }
      )
    );
  };
}
