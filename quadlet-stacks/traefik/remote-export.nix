{
  config,
  lib,
  ...
}:
with lib; let
  cfg = config.hmStacks.traefik;
in {
  options.hmStacks.traefik = {
    remoteExport = {
      enable = mkEnableOption "Export Traefik static configurations even if Traefik is not running locally.";
    };

    dynamicConfigExport = mkOption {
      type = types.attrs;
      default = {};
      description = "Merged dynamic config from all traefik-ext enabled containers.";
    };
  };

  config = mkIf (cfg.enable || cfg.remoteExport.enable) {
    hmStacks.traefik.dynamicConfigExport = let
      containers = attrValues config.virtualisation.quadlet.containers;
      enabledContainers = filter (c: c.traefik-ext.enable) containers;
      exports = map (c: c.traefik-ext.dynamicConfigExport) enabledContainers;
    in
      foldl recursiveUpdate {} exports;
  };
}
