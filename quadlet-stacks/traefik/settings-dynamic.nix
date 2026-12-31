{
  lib,
  cfg,
  stack,
  subdomain,
  hmStacks ? {},
  ...
}: let
  hasAuth = (hmStacks.authelia.enable or false) || ((hmStacks.common.authUrl or null) != null);
in {
  tls = {
    options.default = {
      sniStrict = true;
      minVersion = "VersionTLS12";
      cipherSuites = [
        "TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256"
        "TLS_ECDHE_RSA_WITH_AES_256_GCM_SHA384"
        "TLS_ECDHE_RSA_WITH_CHACHA20_POLY1305"
        "TLS_AES_128_GCM_SHA256"
        "TLS_AES_256_GCM_SHA384"
        "TLS_CHACHA20_POLY1305_SHA256"
      ];
      curvePreferences = ["CurveP521" "CurveP384"];
    };
  };

  http = {
    routers = {
      dashboard = {
        rule = "Host(`${stack}.${subdomain}`)";
        service = "api@internal";
        entryPoints = ["websecure"];
        middlewares = lib.optional hasAuth "authelia" ++ ["private-chain"];
        tls =
          lib.optionalAttrs (cfg.acmeChallenge != "none") {
            certResolver = "letsencrypt";
          }
          // lib.optionalAttrs (cfg.acmeChallenge == "dns") {
            domains = [
              {
                main = cfg.domain;
                sans = ["*.${cfg.domain}" "*.${subdomain}"];
              }
            ];
          };
      };
      dashboard-internal = {
        rule = "Host(`${stack}`) || PathPrefix(`/api`) || PathPrefix(`/dashboard`)";
        service = "api@internal";
        entryPoints = ["api-internal"];
      };
    };
    middlewares = {
      public-chain.chain.middlewares = lib.mkMerge [
        (lib.mkOrder 20 ["public-ratelimit"])
        (lib.mkOrder 90 ["security-headers"])
      ];
      private-chain.chain.middlewares = lib.mkMerge [
        (lib.mkOrder 20 ["ipwhitelist-internal"])
        (lib.mkOrder 90 ["security-headers"])
      ];

      ipwhitelist-internal.ipAllowList.sourceRange = cfg.internalAllowedRanges;

      public-ratelimit.rateLimit = {
        average = 100;
        burst = 100;
      };

      security-headers.headers = {
        hostsProxyHeaders = ["X-Forwarded-Host"];
        stsSeconds = 63072000;
        stsIncludeSubdomains = true;
        stsPreload = true;
        forceSTSHeader = true;
        customFrameOptionsValue = "SAMEORIGIN";
        browserXssFilter = true;
        referrerPolicy = "same-origin";
        permissionsPolicy = "camera=(), microphone=(), geolocation=(), payment=(), usb=(), vr=()";
        customResponseHeaders = {
          X-Robots-Tag = "none,noarchive,nosnippet,notranslate,noimageindex,";
          server = "";
        };
      };
    };
  };
}
