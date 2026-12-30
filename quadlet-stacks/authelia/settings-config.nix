{
  lib,
  cfg,
  appCfg,
  lldapCfg,
  traefikCfg,
  stackCommon,
  ...
}: {
  server = {
    endpoints.authz.forward-auth.implementation = "ForwardAuth";
  };
  log.level = "info";
  theme = "auto";

  authentication_backend = lib.mkIf lldapCfg.enable {
    ldap = {
      address = "ldap://lldap:3890";
      implementation = "lldap";
      base_dn = lldapCfg.baseDn;
      user = "CN=${lldapCfg.adminUser.userName},OU=people,${lldapCfg.baseDn}";

      attributes = {
        extra = {
          sshpubkey = {
            name = "sshpubkey";
            multi_valued = true;
            value_type = "string";
          };
        };
      };
    };

    refresh_interval = "1m";

    # Disable by default as management should happen via LLDAP
    password_reset.disable = true;
    password_change.disable = true;
  };

  session =
    {
      name = "authelia_session";
      same_site = "lax";
      expiration = "1h";
      inactivity = "5m";
      remember_me = "1M";
      cookies = [
        {
          inherit (traefikCfg) domain;
          authelia_url = appCfg.meta.externalUrl;
          name = "authelia_session";
        }
      ];
    }
    // lib.optionalAttrs (cfg.sessionProvider == "redis") {
      redis.host = "127.0.0.1";
      redis.port = 6379;
      # No password by default for internal redis sidecar
    };

  webauthn.enable_passkey_login = true;

  # Per-container access_control.rules and trailing wildcard fallback are assembled in authelia-ext.nix
  access_control.default_policy = "two_factor";

  notifier =
    if (stackCommon.smtp.address != null)
    then {
      smtp =
        {
          address = stackCommon.smtp.address;
        }
        // lib.optionalAttrs (stackCommon.smtp.username != null) {
          username = ''{{ secret "/run/secrets/smtp_username" }}'';
        }
        // lib.optionalAttrs (stackCommon.smtp.fromAddress != null) {
          sender = ''{{ secret "/run/secrets/smtp_from" }}'';
        };
    }
    else {
      filesystem.filename = "/data/notification.txt";
    };
  storage.local.path = "/data/db.sqlite3";
}
