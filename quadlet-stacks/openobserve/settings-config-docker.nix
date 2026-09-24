stackName: stackCommon: appCfg: dexCfg: {
  issuer = "${dexCfg.meta.externalUrl}/dex";
  storage = {
    type = "sqlite3";
    config = {
      file = "/var/dex/dex.db";
    };
  };
  web = {
    http = "0.0.0.0:5556";
  };
  expiry = {
    idTokens = "10m";
    refreshTokens = {
      validIfNotUsedFor = "30m";
    };
  };
  staticClients = [
    {
      id = stackName;
      redirectURIs = [
        "${appCfg.meta.externalUrl}/config/redirect"
      ];
      name = stackName;
      secretEnv = "O2_DEX_CLIENT_SECRET";
    }
  ];
  oauth2 = {
    responseTypes = [
      "code"
    ];
    skipApprovalScreen = true;
  };
  connectors = [
    {
      type = "oidc";
      id = "authelia";
      name = "Authelia";
      config = {
        issuer = stackCommon.authUrl;
        clientID = stackName;
        clientSecret = "$O2_DEX_CLIENT_SECRET";
        redirectURI = "${dexCfg.meta.externalUrl}/dex/callback";
        basicAuthUnsupported = true; # token_endpoint_auth_method: 'client_secret_post'
        getUserInfo = true;
        claimMapping = {
          email = "email";
          name = "name";
          groups = "groups";
          preferred_username = "preferred_username";
        };
        scopes = ["email" "profile" "openid" "groups"];
      };
    }
  ];
}
