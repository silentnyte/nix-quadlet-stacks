# ==============================================================================
# STACK-SOCKETS CONTRACT
# ------------------------------------------------------------------------------
# Input:  virtualisation.quadlet.containers.<name>.stack-sockets = [
#           { port = 80; fileDescriptorName = "web"; isUnix = false; }
#         ]
# Output: Generates companion systemd `.socket` units (e.g. `<name>-80.socket`)
#         Injects socket dependencies (Requires/After) onto the container service
#         Passes listening file descriptors to rootless containers without host root.
# See ARCHITECTURE.md for complete mapping and mechanics.
# ==============================================================================
{
  lib,
  config,
  ...
}:
with lib; let
  # Helper to create socket names
  mkSocketName = {
    unitName,
    port,
    prefix ? "",
    suffix ? ".socket",
  }: "${prefix}${unitName}-${toString port |> replaceStrings ["." ":"] ["_" "-"]}${suffix}";

  # Reusable submodule for socket-activation logic
  socketOptions = {
    name,
    config,
    ...
  }: let
    unitName = name;
    cfg = config.stack-sockets;
  in {
    options.stack-sockets = mkOption {
      type = types.listOf (
        types.submodule {
          options = {
            port = mkOption {
              type = types.oneOf [types.str types.port];
              description = "Port (or path) the socket should listen on";
            };
            fileDescriptorName = mkOption {
              type = types.nullOr types.str;
              default = null;
              description = "Optional FileDescriptorName for the socket.";
            };
            # Support for UDS (Unix Domain Sockets)
            isUnix = mkOption {
              type = types.bool;
              default = false;
              description = "Whether this is a Unix Domain Socket instead of a network port.";
            };
          };
        }
      );
      default = [];
      description = ''
        List of socket activation configurations for this container.
        Each entry should specify a port and optionally a file descriptor name.
        This will create a systemd socket that the container can use.

        Useful for containers like Traefik to access real IPs without proxying.

        For details regarding rootless Podman networking and socket activation
        <https://github.com/eriksjolund/podman-networking-docs>
      '';
    };

    config = mkIf (cfg != []) {
      # Apply dependencies to the generated systemd service
      unitConfig = {
        Requires = mkDefault (concatStringsSep " " (map (sa:
          mkSocketName {
            inherit unitName;
            inherit (sa) port;
          })
        cfg));
        After = mkDefault (concatStringsSep " " (map (sa:
          mkSocketName {
            inherit unitName;
            inherit (sa) port;
          })
        cfg));
      };
    };
  };
in {
  options.virtualisation.quadlet = {
    # Apply to Containers
    containers = mkOption {
      type = types.attrsOf (types.submodule socketOptions);
    };
    # Apply to Pods
    pods = mkOption {
      type = types.attrsOf (types.submodule socketOptions);
    };
  };

  config = {
    systemd.user.sockets = let
      # 1. Collect all Quadlet units that have sockets defined
      allUnits =
        (filterAttrs (_: v: v.stack-sockets != []) config.virtualisation.quadlet.containers)
        // (filterAttrs (_: v: v.stack-sockets != []) config.virtualisation.quadlet.pods);

      # 2. Generator function
      mkSockets = unitName: unitCfg:
        map (sa: let
          # Pods in Quadlet usually result in <name>-pod.service,
          # but containers are usually <name>.service.
          # Check your specific Quadlet implementation for the suffix.
          isPod = hasAttr "podConfig" unitCfg;
          serviceName =
            if isPod
            then "${unitName}-pod.service"
            else "${unitName}.service";
          # This can be used to allow stack-sockets to be used on a child container in a pod
          # serviceName =
          #   if isPod
          #   then "${unitName}-pod.service"
          #   else if (unitCfg.containerConfig.pod or null) != null
          #   then "${unitCfg.containerConfig.pod |> removeSuffix ".pod"}-pod.service"
          #   else "${unitName}.service";
        in
          nameValuePair
          (mkSocketName {
            inherit unitName;
            inherit (sa) port;
            suffix = "";
          })
          {
            Unit = {
              Description = "Socket for ${unitName} (${
                if isPod
                then "Pod"
                else "Container"
              }) on ${toString sa.port}";
            };
            Socket = {
              ListenStream =
                if sa.isUnix
                then "${toString sa.port}"
                else "${toString sa.port}";
              ListenDatagram = mkIf (!sa.isUnix) "${toString sa.port}";
              Service = serviceName;
              FileDescriptorName = mkIf (sa.fileDescriptorName != null) sa.fileDescriptorName;
              # FreeBind allows binding before the address exists
              FreeBind = true;
            };
            Install = {
              WantedBy = ["sockets.target"];
            };
          })
        unitCfg.stack-sockets;
    in
      # 3. Flatten the nested list of attributes
      (mapAttrsToList mkSockets allUnits) |> flatten |> listToAttrs;
  };
}
