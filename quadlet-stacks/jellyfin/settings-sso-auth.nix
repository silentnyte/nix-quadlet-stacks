{
  pkgs,
  stack,
  cfg,
  stackCommon,
}:
pkgs.writeText "SSO-Auth.xml" ''
  <?xml version="1.0" encoding="utf-8"?>
  <PluginConfiguration xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" xmlns:xsd="http://www.w3.org/2001/XMLSchema">
    <SamlConfigs />
    <OidConfigs>
      <item>
        <key>
          <string>authelia</string>
        </key>
        <value>
          <PluginConfiguration>
            <OidEndpoint>${stackCommon.authUrl}</OidEndpoint>
            <OidClientId>${stack}</OidClientId>
            <OidSecret>__OIDC_SECRET__</OidSecret>
            <Enabled>true</Enabled>
            <EnableAuthorization>true</EnableAuthorization>
            <EnableAllFolders>true</EnableAllFolders>
            <EnabledFolders />
            <AdminRoles>
              <string>${cfg.oidc.groups.admin}</string>
            </AdminRoles>
            <Roles>
              <string>${cfg.oidc.groups.admin}</string>
              <string>${cfg.oidc.groups.user}</string>
            </Roles>
            <EnableFolderRoles>false</EnableFolderRoles>
            <EnableLiveTvRoles>false</EnableLiveTvRoles>
            <EnableLiveTv>false</EnableLiveTv>
            <EnableLiveTvManagement>false</EnableLiveTvManagement>
            <LiveTvRoles />
            <LiveTvManagementRoles />
            <FolderRoleMappings />
            <RoleClaim>groups</RoleClaim>
            <OidScopes>
              <string>groups</string>
            </OidScopes>
            <CanonicalLinks></CanonicalLinks>
            <DisableHttps>false</DisableHttps>
            <DisablePushedAuthorization>true</DisablePushedAuthorization>
            <SchemeOverride>https</SchemeOverride>
            <DoNotValidateEndpoints>false</DoNotValidateEndpoints>
            <DoNotValidateIssuerName>false</DoNotValidateIssuerName>
          </PluginConfiguration>
        </value>
      </item>
    </OidConfigs>
  </PluginConfiguration>
''
