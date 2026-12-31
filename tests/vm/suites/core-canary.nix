# Combined 8-stack core infrastructure canary suite.
# Exercises sockets, pods (keep-id + Valkey IPC), secrets, files, Traefik + CrowdSec bouncer,
# LLDAP + Authelia OIDC + Vaultwarden, Socket Proxy, Gatus, and Alloy in one VM.
{stackTestModules}: {lib, ...}: {
  imports = [
    stackTestModules.traefik
    stackTestModules.socket-proxy
    stackTestModules.lldap
    stackTestModules.authelia
    stackTestModules.crowdsec
    stackTestModules.gatus
    stackTestModules.alloy
    stackTestModules.vaultwarden
  ];

  hmStacksTests = {
    memorySize = lib.mkDefault 4096;
    diskSize = lib.mkDefault 12288;
  };
}
