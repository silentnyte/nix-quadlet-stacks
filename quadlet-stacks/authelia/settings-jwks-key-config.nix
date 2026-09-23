{pkgs}:
pkgs.writeText "jwks_key_config.yml" ''
  identity_providers:
    oidc:
      jwks:
        - key: {{ secret "/run/secrets/oidc_rsa.key" | mindent 10 "|" | msquote }}
''
