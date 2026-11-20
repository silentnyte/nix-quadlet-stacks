{
  lib,
  cfg,
  ...
}: {
  unified_alerting = {
    enabled = cfg.alerting != null;
  };
  alerting = {
    enabled = cfg.alerting != null;
  };
  "auth.anonymous" = {
    enabled = lib.mkIf (!cfg.oidc.enable) "true";
    org_role = "Viewer"; # Anonymous admin access is deprecated in Grafana v9.4
  };
  security = {
    admin_user = cfg.adminUser.userName;
    admin_email = cfg.adminUser.email;
    admin_password = "$__file{/run/secrets/admin_password}";
    x_xss_protection = "false";
  };
  # auth = {
  #   disable_login_form = true;
  # };
  # plugins = {
  #   disable_plugins = "grafana-pathfinder-app";
  # };
}
