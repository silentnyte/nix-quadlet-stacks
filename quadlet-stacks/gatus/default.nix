# Stack docs: <https://gatus.io/docs>
{
  config,
  lib,
  pkgs,
  stackCommon,
  systemInfo,
  ...
}:
with lib; let
  stack = "gatus";
  stackMeta = {
    displayName = "Gatus";
    group = "Observability";
    description = "Monitors service health and uptime dynamically";
  };

  cfg = config.hmStacks.${stack};
  appCfg = config.virtualisation.quadlet.containers.${stack};
  dataDir = "${config.hmStacks.common.stacksDataDir}/${stack}";
  configDir = "${stackCommon.stacksConfigDir}/${stack}";

  yaml = pkgs.formats.yaml {};

  mkAlert = alert:
    {inherit (alert) type;}
    // optionalAttrs (alert.description != "") {inherit (alert) description;}
    // optionalAttrs (alert.failureThreshold != null) {"failure-threshold" = alert.failureThreshold;}
    // optionalAttrs (alert.sendOnResolved != null) {"send-on-resolved" = alert.sendOnResolved;};

  mkEndpoint = ext:
    {
      inherit (ext) url interval conditions;
      name = ext.displayName;
    }
    // optionalAttrs (ext.group != null) {inherit (ext) group;}
    // optionalAttrs (ext.alerts != []) {alerts = map mkAlert ext.alerts;}
    // ext.extraConfig;

  mkGatusEndpoints = containers:
    concatLists (
      mapAttrsToList (
        _cName: container: let
          ext = container.gatus-ext;
        in
          if !ext.enable
          then []
          else [(mkEndpoint ext)] ++ (map mkEndpoint ext.extraEndpoints)
      ) (filterAttrs (_n: c: c.gatus-ext.enable) containers)
    );
in {
  options.hmStacks.${stack} = {
    enable = mkEnableOption stackMeta.displayName;

    # renovate: datasource=docker depName=ghcr.io/twin/gatus
    imageVersion = mkOption {
      type = types.str;
      default = "v5.37.0";
      description = "The specific container image tag/version to deploy.";
    };

    settingsFile = mkOption {
      inherit (yaml) type;
      apply = yaml.generate "config.yaml";
      description = ''
        Structured configuration settings for ${stackMeta.displayName}.
        These values are serialized to YAML and provided to the container.

        <https://gatus.io/docs>
      '';
    };

    ntfyAdminToken = mkOption {
      type = types.nullOr types.path;
      default =
        if config.hmStacks.ntfy.enable or false
        then config.hmStacks.ntfy.ntfyAdminToken
        else null;
      example = config.sops.secrets."ntfy/ntfy_admin_token".path;
      description = "Path to the ntfy admin token secret file (NTFY_ADMIN_TOKEN).";
    };

    extraEndpoints = mkOption {
      type = types.listOf types.attrs;
      default = [];
      description = ''
        List of additional Gatus endpoint definitions to monitor directly.
        <https://gatus.io/docs/endpoints>
      '';
    };
  };

  config = mkIf cfg.enable (let
    extEndpoints = mkGatusEndpoints config.virtualisation.quadlet.containers;
  in {
    hmStacks.${stack}.settingsFile = mkDefault (let
      baseSettings = import ./settings-config.nix;
    in
      baseSettings
      // {
        endpoints =
          (baseSettings.endpoints or [])
          ++ extEndpoints
          ++ (map (ep: {interval = "60s";} // ep) cfg.extraEndpoints);
      });

    virtualisation.quadlet.containers.${stack} = {
      meta =
        stackMeta
        // {
          port = mkDefault "8080";
          socketProxy = mkDefault true;
          subdomain = mkDefault "${stack}.${systemInfo.subdomain}";
        };

      socket-proxy-ext.permissions = {
        GET = [
          config.hmStacks.socket-proxy.sections.containers
        ];
      };

      stack-files = [
        "${cfg.settingsFile}:${configDir}/config.yaml"
      ];

      stack-secrets = mkIf (stackCommon.ntfyUrl != null && cfg.ntfyAdminToken != null) {
        "ntfy_admin_token" = {
          source = cfg.ntfyAdminToken;
          type = "env";
          target = "NTFY_ADMIN_TOKEN";
        };
      };

      containerConfig = {
        image = "ghcr.io/twin/gatus:${cfg.imageVersion}";

        # Dockerfile HEALTHCHECK `wget --no-verbose --tries=1 --spider -Y off http://127.0.0.1:$PORT/api/healthcheck || exit 1`
        healthCmd = "wget -q -O /dev/null -T 3 -t 1 -Y off -nv http://127.0.0.1:${appCfg.meta.port}/api/healthcheck";

        volumes = [
          "${pkgs.tzdata}/share/zoneinfo:/usr/share/zoneinfo:ro"
          "${dataDir}:/data:rw"
          "${configDir}:/config:rw"
          # Socket mount is managed by socket-proxy-ext
        ];

        environments = {
          GATUS_LOG_LEVEL = "WARN";
          NTFY_URL = stackCommon.ntfyUrl;
        };
      };

      homepage-ext.widget = mkDefault {
        type = "gatus";
        url = appCfg.meta.internalUrl;
      };
    };
  });
}
