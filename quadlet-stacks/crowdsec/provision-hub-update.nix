{
  pkgs,
  lib,
  stack,
}:
pkgs.writeShellApplication {
  name = "crowdsec-hub-update";
  runtimeInputs = [pkgs.podman];
  text =
    [
      "hub update"
      "hub upgrade"
      "collections upgrade -a"
      "parsers upgrade -a"
      "scenarios upgrade -a"
    ]
    |> lib.concatMapStringsSep "\n" (c: "podman exec ${stack} cscli " + c);
}
