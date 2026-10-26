{
  config,
  lib,
  pkgs,
  ...
}:
with lib; let
  stack = "crowdsec";
  cfg = config.hmStacks.${stack};

  upgradeScript = pkgs.writeShellApplication {
    name = "crowdsec-upgrade";
    runtimeInputs = [pkgs.podman];
    text =
      [
        "hub update"
        "hub upgrade"
        "collections upgrade -a"
        "parsers upgrade -a"
        "scenarios upgrade -a"
      ]
      |> concatMapStringsSep "\n" (c: "podman exec ${stack} cscli " + c);
  };
in {
  config = mkIf cfg.enable {
    systemd.user = {
      timers."crowdsec-upgrade" = {
        Timer = {
          OnCalendar = "01:30";
          Persistent = true;
        };
        Install = {
          WantedBy = ["timers.target"];
        };
      };

      services."crowdsec-upgrade" = {
        Service = {
          Type = "oneshot";
          ExecStart = getExe upgradeScript;
        };
      };
    };
  };
}
