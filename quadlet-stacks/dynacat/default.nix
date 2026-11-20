# Stack docs: <https://dynacat.artur.zone>
{
  config,
  lib,
  pkgs,
  systemInfo,
  stackCommon,
  mkSettingsOption,
  ...
}:
with lib; let
  stack = "dynacat";
  stackMeta = {
    displayName = "Dynacat";
    group = "Observability";
    description = "Dynamic dashboard for aggregating feeds, widgets, and services";
  };

  cfg = config.hmStacks.${stack};
  appCfg = config.virtualisation.quadlet.containers.${stack};
  dataDir = "${stackCommon.stacksDataDir}/${stack}";
  configDir = "${stackCommon.stacksConfigDir}/${stack}";

  yaml = pkgs.formats.yaml {};
  homeTemplate = ''
    - name: Home
      columns:
        - size: small
          widgets:
            - type: search
            - type: clock
              hour-format: 24h
        - size: full
          widgets:
            - type: bookmarks
              groups:
                - title: Quick Links
                  links:
                    - title: Dynacat Docs
                      url: https://dynacat.artur.zone
  '';
  pageList =
    mapAttrsToList (fileName: page: {
      inherit fileName;
      inherit (page) rank;
      config = removeAttrs page ["rank"];
    })
    cfg.pages
    |> sortOn (p: p.rank);
in {
  imports = [
    ./oidc.nix
  ];

  options.hmStacks.${stack} = {
    enable = mkEnableOption stackMeta.displayName;

    # renovate: datasource=docker depName=ghcr.io/panonim/dynacat
    imageVersion = mkOption {
      type = types.str;
      default = "3.0.2";
      description = "The specific container image tag/version to deploy.";
    };

    adminUser = mkOption {
      type = types.attrs;
      default = systemInfo.adminUser;
      description = "The administrative user record for initial setup or authentication.";
    };

    authSecret = mkOption {
      type = types.nullOr types.path;
      default = null;
      example = config.sops.secrets."dynacat/auth_secret".path;
      description = "Path to the secret key file used for authentication session encryption.";
    };

    settings = mkSettingsOption {
      format = yaml;
      fileName = "dynacat.yml";
      description = ''
        Structured configuration settings for ${stackMeta.displayName}.
        Serialized to YAML and mounted via `stack-files`. Override with a custom path to supply an external file.

        <https://dynacat.artur.zone/#configuration>
      '';
    };

    pages = mkOption {
      type = types.attrsOf (types.submodule ({name, ...}: {
        freeformType = yaml.type;
        options = {
          name = mkOption {
            type = types.str;
            default = name;
            description = "The display name/tab title of the page. Defaults to the attribute name.";
          };
          rank = mkOption {
            type = types.int;
            default = 1000;
            description = "Display order of the page after Home (lower values appear first).";
          };
          columns = mkOption {
            type = types.either (types.listOf types.attrs) (types.attrsOf (types.submodule {
              freeformType = yaml.type;
              options = {
                size = mkOption {
                  type = types.enum ["small" "full"];
                  default = "full";
                  description = "The size of the column.";
                };
                rank = mkOption {
                  type = types.int;
                  default = 1000;
                  description = "The order of the column on the page.";
                };
              };
            }));
            apply = columns:
              if builtins.isList columns
              then columns
              else
                attrValues columns
                |> sortOn (c: c.rank)
                |> map (c: removeAttrs c ["rank"]);
            description = "The columns to display on the page.";
          };
        };
      }));
      default = {};
      description = "Declarative Dynacat pages rendered to individual pages/<name>.yml files and included in dynacat.yml.";
    };
  };

  config = mkIf cfg.enable {
    assertions = [
      {
        assertion = !cfg.oidc.enable || (cfg.authSecret != null);
        message = "hmStacks.${stack}.oidc.enable requires hmStacks.${stack}.authSecret to be set.";
      }
    ];

    hmStacks.${stack}.settings = {
      server = {
        host = mkDefault "0.0.0.0";
        port = toInt appCfg.meta.port;
        cache-dir = mkDefault "/app/assets/.cache";
        proxied = mkDefault true;
      };
      pages = mkDefault (
        [{"$include" = "pages/home.yml";}]
        ++ map (p: {"$include" = "pages/${p.fileName}.yml";}) pageList
      );
    };

    virtualisation.quadlet.containers.${stack} = {
      meta =
        stackMeta
        // {
          port = mkDefault "8080";
          socketProxy = mkDefault true;
          healthPath = mkDefault "/api/healthz";
        };

      socket-proxy-ext.permissions = {
        GET = with config.hmStacks.socket-proxy.sections; [
          containers
        ];
      };

      serviceConfig.ExecStartPre = [
        (getExe (pkgs.writeShellScriptBin "seed-dynacat-home" ''
                    mkdir -p "${configDir}/pages"
                    if [ ! -f "${configDir}/pages/home.yml" ] || ! grep -q 'size: full' "${configDir}/pages/home.yml"; then
                      cat <<'EOF' > "${configDir}/pages/home.yml"
          ${homeTemplate}
          EOF
                      chmod 0644 "${configDir}/pages/home.yml"
                    fi
        ''))
      ];

      stack-files =
        ["${cfg.settings}:${configDir}/dynacat.yml"]
        ++ map (p: "${yaml.generate "${p.fileName}.yml" [p.config]}:${configDir}/pages/${p.fileName}.yml") pageList;

      stack-secrets = mkIf (cfg.authSecret != null) {
        "auth_secret" = {
          source = cfg.authSecret;
          type = "env";
          target = "AUTH_SECRET";
        };
      };

      containerConfig = {
        image = "ghcr.io/panonim/dynacat:${cfg.imageVersion}";

        healthCmd = "wget -q -O /dev/null -T 3 -t 1 -Y off -nv http://127.0.0.1:${appCfg.meta.port}${appCfg.meta.healthPath}";

        volumes = [
          "${configDir}:/app/config:rw"
          "${dataDir}/assets:/app/assets:rw"
        ];
      };
    };
  };
}
