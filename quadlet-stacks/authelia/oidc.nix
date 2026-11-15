{
  config,
  lib,
  pkgs,
  stackCommon,
  ...
}:
with lib; let
  stack = "authelia";
  cfg = config.hmStacks.${stack};
  configDir = "${stackCommon.stacksConfigDir}/${stack}";
  yaml = pkgs.formats.yaml {};

  # --- OIDC helpers ---

  # Whether OIDC is fully active (enabled + at least one client registered)
  oidcEnabled = cfg.oidc.enable && (length (attrValues cfg.oidc.clients) > 0);

  # Container-internal path for a client's secret hash file
  mkClientSecretPath = clientName: "/run/secrets/oidc_client_secret_${clientName}";

  # Clients that have a client_secret set
  secretClients =
    cfg.oidc.clients
    |> filterAttrs (_: v: v.client_secret != null);

  # Rewrite client_secret file paths → gomplate template reading the mounted file
  mappedOidcClients = mapAttrs (k: v:
    if secretClients ? ${k}
    then v // {client_secret = ''{{ secret "${mkClientSecretPath k}" }}'';}
    else v)
  cfg.oidc.clients;
in {
  options.hmStacks.${stack}.oidc = {
    enable = mkEnableOption "OIDC Support";

    settingsFile = mkOption {
      type = types.path;
      description = "Path to the JWKS key configuration file.";
      default = pkgs.callPackage ./settings-jwks-key-config.nix {};
    };

    defaultclientSecret = mkOption {
      type = types.nullOr types.path;
      default = null;
      description = "Default raw client secret file to use for OIDC clients if not specified.";
    };

    defaultclientSecretHash = mkOption {
      type = types.nullOr types.path;
      default = null;
      description = "Default client secret hash file to use for OIDC clients if not specified.";
    };

    defaultAllowPolicy = lib.mkOption {
      type = lib.types.enum ["one_factor" "two_factor"];
      default = "two_factor";
      description = ''
        Default policy to apply for allowed access. Will be used as a default for OIDC Authorization Policies.
        <https://www.authelia.com/configuration/identity-providers/openid-connect/clients/#authorization_policy>
      '';
    };

    defaultConsentDuration = mkOption {
      type = types.str;
      default = "1 month";
      description = ''
        Default duration of pre-configured consent for OIDC clients using consent_mode `pre-configured` or `auto`.
        <https://www.authelia.com/configuration/identity-providers/openid-connect/clients/#pre_configured_consent_duration>
      '';
    };

    hmacSecretFile = mkOption {
      type = types.path;
      description = ''
        Path to the file containing the HMAC secret. Sets AUTHELIA_IDENTITY_PROVIDERS_OIDC_HMAC_SECRET_FILE.
        <https://www.authelia.com/configuration/identity-providers/openid-connect/provider/#hmac_secret>
      '';
    };

    jwksRsaKeyFile = mkOption {
      type = types.path;
      description = ''
        Path to the file containing the RSA private key for JWKS (RS256).
        Mounted and read by Authelia via gomplate filters.

        Generate with:
          podman run --rm ghcr.io/authelia/authelia:latest authelia crypto certificate rsa generate --common-name authelia

        <https://www.authelia.com/configuration/identity-providers/openid-connect/provider/#key>
      '';
    };

    clients = mkOption {
      description = ''
        OIDC client configuration.
        Each attribute key becomes the client_id by default.
        <https://www.authelia.com/configuration/identity-providers/openid-connect/clients/>
      '';
      default = {};
      type = types.attrsOf (
        types.submodule (
          {name, ...}: {
            freeformType = yaml.type;
            options = {
              client_id = mkOption {
                type = types.str;
                default = name;
              };
              client_secret = mkOption {
                type = types.nullOr (types.either types.str types.path);
                default = null;
                description = ''
                  Path to a file containing the pre-hashed client secret.
                  Used by Authelia to verify the client secret.
                  The file is mounted into the Authelia container and read at startup
                  via gomplate templating.

                  Generate the hash with:
                    authelia crypto hash generate pbkdf2 --no-confirm --password "$(cat secret-file)"
                '';
              };
            };
          }
        )
      );
    };
  };

  config = mkIf (cfg.enable && oidcEnabled) {
    hmStacks.${stack}.settings = mkIf oidcEnabled (mkDefault {
      identity_providers.oidc = {
        # HMAC secret and JWKS key are injected via pod secrets + gomplate (see jwks_key_config.yml)
        lifespans = {
          access_token = mkDefault "1h";
          authorize_code = mkDefault "1m";
          id_token = mkDefault "1h";
          refresh_token = mkDefault "90m";
        };
        clients = attrValues mappedOidcClients;
        # Expose LLDAP-provisioned SSH public keys as a reusable OIDC scope and claims policy
        claims_policies.sshpubkey = mkIf config.hmStacks.lldap.enable {
          custom_claims.sshpubkey.attribute = "sshpubkey";
        };
        scopes.sshpubkey = mkIf config.hmStacks.lldap.enable {
          claims = ["sshpubkey"];
        };
      };
    });

    virtualisation.quadlet.containers."${stack}-main" = {
      stack-secrets =
        {
          "oidc_hmac_secret" = {source = cfg.oidc.hmacSecretFile;};
          "oidc_rsa.key" = {source = cfg.oidc.jwksRsaKeyFile;};
        }
        # Mount each client's secret hash file into the container
        // (mapAttrs' (k: v: nameValuePair "oidc_client_secret_${k}" {source = v.client_secret;}) secretClients);

      stack-files = [
        "${cfg.oidc.settingsFile}:${configDir}/jwks_key_config.yml"
      ];

      containerConfig = {
        environments = {
          AUTHELIA_IDENTITY_PROVIDERS_OIDC_HMAC_SECRET_FILE = "/run/secrets/oidc_hmac_secret";
          # Enable gomplate templating for JWKS key injection and client secret resolution
          X_AUTHELIA_CONFIG_FILTERS = "template";
          X_AUTHELIA_CONFIG = "/config/configuration.yml,/config/jwks_key_config.yml";
        };
      };
    };
  };
}
