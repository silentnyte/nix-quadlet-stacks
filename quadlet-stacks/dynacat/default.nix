# Stack docs: <https://dynacat.artur.zone>
{
  config,
  lib,
  pkgs,
  systemInfo,
  stackCommon,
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

    userCss = mkOption {
      type = types.lines;
      default = "";
      description = "Custom CSS to apply to Dynacat.";
    };

    settings = mkOption {
      type = types.submodule {
        freeformType = yaml.type;
        options = {
          pages = mkOption {
            type = types.either (types.listOf types.attrs) (types.attrsOf (types.submodule ({name, ...}: {
              freeformType = yaml.type;
              options = {
                name = mkOption {
                  type = types.str;
                  default = lib.toSentenceCase name;
                  defaultText = literalExpression ''lib.toSentenceCase <pageName>'';
                  description = "The name of the page. Default to the attribute name.";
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
            })));
            default = {};
            apply = pages:
              if builtins.isList pages
              then pages
              else attrValues pages;
            description = "Pages configuration for Dynacat.";
          };
        };
      };
      default = {};
      description = ''
        Structured configuration settings for Dynacat.
        These values are serialized to YAML and provided to the container as dynacat.yml.

        <https://dynacat.artur.zone/#configuration>
      '';
    };

    settingsFile = mkOption {
      type = types.path;
      description = "Generated configuration YAML file for Dynacat.";
      default = yaml.generate "dynacat.yml" cfg.settings;
    };

    systemPageName = mkOption {
      type = types.str;
      default = systemInfo.systemName;
      description = "Name/tab title and filename for this system's Nix-managed container page.";
    };

    extraPages = mkOption {
      type = types.listOf types.str;
      default = [];
      description = "List of extra page names to include in dynacat.yml (e.g. ['m1s', 'vps']).";
    };

    homeTemplate = mkOption {
      type = types.lines;
      default = ''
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
      description = "Initial seed template for pages/home.yml if the file does not already exist.";
    };

    systemPage = mkOption {
      type = types.submodule {
        freeformType = yaml.type;
        options = {
          name = mkOption {
            type = types.str;
            default = cfg.systemPageName;
            description = "The name of the system page.";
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
            description = "The columns to display on the system page.";
          };
        };
      };
      default = {};
      description = "Structured configuration for the Nix-managed system page.";
    };

    systemPageFile = mkOption {
      type = types.path;
      description = "Generated YAML file for the Nix-managed system page.";
      default = yaml.generate "${cfg.systemPageName}.yml" [cfg.systemPage];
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
      theme = mkIf (cfg.userCss != "") {
        custom-css-file = mkDefault "/assets/user.css";
      };
      pages = mkDefault (
        [
          {"$include" = "pages/home.yml";}
          {"$include" = "pages/${cfg.systemPageName}.yml";}
        ]
        ++ map (p: {"$include" = "pages/${p}.yml";}) cfg.extraPages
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
          ${cfg.homeTemplate}
          EOF
                      chmod 0644 "${configDir}/pages/home.yml"
                    fi
        ''))
      ];

      stack-files =
        [
          "${cfg.settingsFile}:${configDir}/dynacat.yml"
          "${cfg.systemPageFile}:${configDir}/pages/${cfg.systemPageName}.yml"
        ]
        ++ optional (cfg.userCss != "") "${pkgs.writeText "user.css" cfg.userCss}:${dataDir}/assets/user.css";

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
