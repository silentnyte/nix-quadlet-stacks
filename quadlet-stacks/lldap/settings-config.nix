{cfg, ...}: {
  ldap_base_dn = cfg.baseDn;
  ldap_user_dn = cfg.adminUser.userName;
  ldap_user_email = cfg.adminUser.email;
  database_url = "sqlite:///data/users.db?mode=rwc";
  key_file = "";
  # Default ports
  ldap_port = 3890;
  http_port = 17170;
}
