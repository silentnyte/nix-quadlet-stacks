{
  config,
  lib,
  pkgs,
  stackCommon,
  ...
}:
with lib; let
  stack = "node-red";
  cfg = config.hmStacks.${stack};
  appCfg = config.virtualisation.quadlet.containers.${stack};
  oidcCfg = config.hmStacks.authelia.oidc;
  dataDir = "${stackCommon.stacksDataDir}/${stack}";
  authUrl = defaultTo "" stackCommon.authUrl;

  fetchNpmTarball = {
    name,
    version,
    hash,
  }:
    pkgs.fetchurl {
      url = "https://registry.npmjs.org/${name}/-/${name}-${version}.tgz";
      inherit hash;
    };

  # Renovate tracks npm versions below; update the Nix SRI hash manually when bumping.
  passportOpenidconnect = fetchNpmTarball {
    name = "passport-openidconnect";
    # renovate: datasource=npm depName=passport-openidconnect
    version = "0.1.2";
    hash = "sha256-G7ovKPq3mDlhFpZqia+po+HaXEIMQZCp1JmqljyM3bU=";
  };

  oauth = fetchNpmTarball {
    name = "oauth";
    # renovate: datasource=npm depName=oauth
    version = "0.10.2";
    hash = "sha256-hU11qnOIJ5Ui547OFzONhkU9YyrjWn2F2XnH5RqXDaA=";
  };

  passportStrategy = fetchNpmTarball {
    name = "passport-strategy";
    # renovate: datasource=npm depName=passport-strategy
    version = "1.0.0";
    hash = "sha256-+RX+IK2hm5q8laDl8RPWZpZNkiyOyX8oOuAOzk3zySA=";
  };

  # Bundle passport-openidconnect and its two pure-JS dependencies in a read-only directory
  # so Node-RED's writable /data/node_modules remains untouched for Palette Manager installs.
  oidcNodeModules = pkgs.runCommand "node-red-oidc-node-modules" {} ''
    mkdir -p "$out/passport-openidconnect" "$out/oauth" "$out/passport-strategy"
    tar -xzf "${passportOpenidconnect}" --strip-components=1 -C "$out/passport-openidconnect"
    tar -xzf "${oauth}" --strip-components=1 -C "$out/oauth"
    tar -xzf "${passportStrategy}" --strip-components=1 -C "$out/passport-strategy"
  '';

  oidcAuthConfig = pkgs.writeText "nix-oidc-auth.js" ''
    // Managed by Nix (hmStacks.node-red.oidc)
    const fs = require("fs");

    module.exports = {
      type: "strategy",
      strategy: {
        name: "openidconnect",
        label: "Sign in with Authelia",
        icon: "fa-openid",
        strategy: require("passport-openidconnect").Strategy,
        options: {
          issuer: "${authUrl}",
          authorizationURL: "${authUrl}/api/oidc/authorization",
          tokenURL: "${authUrl}/api/oidc/token",
          userInfoURL: "${authUrl}/api/oidc/userinfo",
          clientID: "${stack}",
          clientSecret: fs.readFileSync("/run/secrets/oidc_client_secret", "utf8").trim(),
          callbackURL: "${appCfg.meta.externalUrl}/auth/strategy/callback/",
          scope: ["openid", "email", "profile", "groups"],
          proxy: true,
          verify: function(issuer, profile, done) {
            if (profile && !profile.username && profile._json && profile._json.preferred_username) {
              profile.username = profile._json.preferred_username;
            }
            done(null, profile);
          }
        }
      },
      users: function(user) {
        return Promise.resolve({ username: user, permissions: "*" });
      }
    };
  '';

  seedSettingsJs = pkgs.writeText "settings.js" ''
    module.exports = {
      flowFile: "flows.json",
      flowFilePretty: true,
      uiPort: process.env.PORT || 1880,
      diagnostics: {
        enabled: true,
        ui: true
      },
      runtimeState: {
        enabled: false,
        ui: false
      },
      logging: {
        console: {
          level: "info",
          metrics: false,
          audit: false
        }
      },
      editorTheme: {
        projects: {
          enabled: false
        },
        tours: false
      }
    };
  '';

  provisionOidcSettingsScript = pkgs.writeShellApplication {
    name = "node-red-provision-oidc";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.gnugrep
      pkgs.gnused
    ];
    text = ''
      SETTINGS="${dataDir}/settings.js"
      if [ ! -f "$SETTINGS" ]; then
        install -D -m 0640 "${seedSettingsJs}" "$SETTINGS"
      fi
      if grep -q "^// BEGIN NIX OIDC$" "$SETTINGS"; then
        sed -i '/^\/\/ BEGIN NIX OIDC$/,/^\/\/ END NIX OIDC$/d' "$SETTINGS"
      fi
      cat <<'EOF' >> "$SETTINGS"
      // BEGIN NIX OIDC
      module.exports.adminAuth = require("./nix-oidc-auth.js");
      // END NIX OIDC
      EOF
    '';
  };
in {
  options.hmStacks.${stack}.oidc = {
    enable = mkEnableOption ''
      OIDC SSO integration with Authelia for Node-RED using `passport-openidconnect`.
      Registers an OIDC client in Authelia, mounts `passport-openidconnect` via `NODE_PATH`,
      and wires `adminAuth` in `${dataDir}/settings.js`.

      <https://www.authelia.com/integration/openid-connect/clients/node-red/>
      <https://nodered.org/docs/user-guide/runtime/securing-node-red#oauthopenid-based-authentication>
    '';

    clientSecret = mkOption {
      type = types.path;
      default = oidcCfg.defaultClientSecret;
      description = "Path to the raw OIDC client secret file.";
    };

    clientSecretHash = mkOption {
      type = types.path;
      default = oidcCfg.defaultClientSecretHash;
      description = "Path to the hashed OIDC client secret file (used by Authelia).";
    };

    groups = {
      admin = mkOption {
        type = types.str;
        default = "${stack}_admin";
        description = "LLDAP group whose members are assigned the 'Admin' role.";
      };

      user = mkOption {
        type = types.str;
        default = "${stack}_user";
        description = "LLDAP group whose members are assigned the 'User' role.";
      };
    };
  };

  config = mkIf (cfg.enable && cfg.oidc.enable) {
    assertions = [
      {
        assertion = stackCommon.authUrl != null;
        message = "hmStacks.${stack}.oidc.enable requires hmStacks.common.authUrl to be set (or Authelia enabled on this host).";
      }
    ];

    hmStacks.authelia = {
      oidc.clients.${stack} = {
        client_id = stack;
        client_name = "Node-RED";
        client_secret = mkDefault cfg.oidc.clientSecretHash;
        public = false;
        authorization_policy = mkDefault stack;
        # passport-openidconnect does not support PKCE
        require_pkce = false;
        pkce_challenge_method = "";
        pre_configured_consent_duration = mkDefault oidcCfg.defaultConsentDuration;
        redirect_uris = [
          "${appCfg.meta.externalUrl}/auth/strategy/callback/"
        ];
        scopes = ["openid" "email" "profile" "groups"];
        response_types = ["code"];
        grant_types = ["authorization_code"];
        access_token_signed_response_alg = "none";
        userinfo_signed_response_alg = "none";
        token_endpoint_auth_method = "client_secret_post";
        claims_policy = stack;
      };

      settings = mkDefault {
        identity_providers.oidc = {
          # Include user claims in the ID token (Authelia v4.39+ omits them by default)
          claims_policies.${stack}.id_token = [
            "email"
            "name"
            "groups"
            "preferred_username"
          ];
          authorization_policies.${stack} = {
            default_policy = "deny";
            rules = [
              {
                policy = mkDefault oidcCfg.defaultAllowPolicy;
                subject = [
                  "group:${cfg.oidc.groups.admin}"
                  "group:${cfg.oidc.groups.user}"
                ];
              }
            ];
          };
        };
      };
    };

    hmStacks.lldap.bootstrap.groups = mkIf config.hmStacks.lldap.enable {
      ${cfg.oidc.groups.admin} = {};
      ${cfg.oidc.groups.user} = {};
    };

    virtualisation.quadlet.containers.${stack} = {
      # Run after stack-files so any custom cfg.settings is installed before wiring adminAuth
      serviceConfig.ExecStartPre = mkAfter [
        (getExe provisionOidcSettingsScript)
      ];

      stack-files = [
        "${oidcAuthConfig}:${dataDir}/nix-oidc-auth.js"
      ];

      stack-secrets = {
        "oidc_client_secret" = {source = cfg.oidc.clientSecret;};
      };

      containerConfig = {
        volumes = [
          "${oidcNodeModules}:/opt/oidc-node-modules:ro"
        ];

        environments = {
          NODE_PATH = "/usr/src/node-red/node_modules:/data/node_modules:/opt/oidc-node-modules";
        };
      };
    };
  };
}
