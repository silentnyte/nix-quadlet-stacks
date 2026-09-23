{
  cfg,
  lib,
  stack,
  stackCommon,
}: let
  domainList = cfg.domains;
in {
  app.dashboard_url = cfg.dashboardUrl;
  telemetry.anonymous_usage = false;

  domains =
    builtins.foldl' (
      acc: domain:
        acc
        // {
          "domain${toString (builtins.length (builtins.attrNames acc) + 1)}" = {
            base_domain = domain.baseDomain;
            cert_resolver = domain.certResolver;
            prefer_wildcard_cert = domain.preferWildcardCert;
          };
        }
    ) {}
    domainList;

  gerbil = {
    base_endpoint = cfg.gerbilBaseEndpoint;
    start_port = 51820;
  };

  server = {
    internal_hostname = stack;
  };

  email = lib.optionalAttrs (stackCommon.smtp.host != null) {
    smtp_host = stackCommon.smtp.host;
    smtp_port = stackCommon.smtp.port;
  };

  flags = {
    allow_raw_resources = true;
    require_email_verification = false;
    disable_signup_without_invite = true;
    disable_user_create_org = true;
    enable_integration_api = true;
  };
}
