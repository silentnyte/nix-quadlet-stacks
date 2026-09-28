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
    (import ../docker-socket-proxy/mkSocketProxyOptionModule.nix {
      inherit stack;
      targetLocation = "/var/run/docker.sock";
    })
  ];

  options.hmStacks.${stack} = {
    enable = mkEnableOption stackMeta.displayName;

    imageVersion = mkOption {
      type = types.str;
      default = "3.0.0";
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
      pages.home = {
        name = mkDefault "Home";
        columns.main = mkDefault {
          size = "small";
          rank = mkDefault 500;
          widgets = [
            {
              type = "search";
            }
            {
              type = "clock";
              hour-format = "24h";
            }
          ];
        };
      };
    };

    virtualisation.quadlet.containers.${stack} = {
      meta =
        stackMeta
        // {
          port = mkDefault "8080";
          healthPath = mkDefault "/api/healthz";
        };

      stack-files =
        [
          "${cfg.settingsFile}:${configDir}/dynacat.yml"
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

        volumes = [
          "${configDir}:/app/config:rw"
          "${dataDir}/assets:/app/assets:rw"
        ];
      };
    };
  };
}
