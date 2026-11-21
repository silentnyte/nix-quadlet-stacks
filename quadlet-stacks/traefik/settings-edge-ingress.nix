{
  lib,
  cfg,
  ...
}:
with lib; let
  activeEdgeServices = filterAttrs (_name: svc: svc.mode != "blocked") cfg.edgeIngress.services;
  proxyAuthEnabled = cfg.edgeIngress.proxyAuth.enable && (cfg.edgeIngress.proxyAuth.secret != null);
  defaultPort =
    if cfg.edgeIngress.mtls.enable
    then 8443
    else 443;
in {
  http = {
    routers =
      mapAttrs' (name: svc: {
        name = "${name}-edge";
        value = {
          rule =
            "Host(`${svc.subdomain}.${cfg.domain}`)"
            + (optionalString (svc.extraRule or null != null) " && (${svc.extraRule})");
          service = "${name}-edge";
          entryPoints = [
            "websecure"
            "websecure-internal"
          ];
          middlewares =
            (
              if svc.mode == "public"
              then ["public-chain@file"]
              else ["private-chain@file"]
            )
            ++ (optional proxyAuthEnabled "edge-proxy-auth@file");
          tls = {
            certResolver = "letsencrypt";
          };
        };
      })
      activeEdgeServices;

    services =
      mapAttrs' (name: svc: {
        name = "${name}-edge";
        value = {
          loadBalancer = {
            servers = [
              {
                url = "${svc.scheme}://${cfg.edgeIngress.nodeAddresses.${svc.node}}:${toString (
                  if svc.port != null
                  then svc.port
                  else defaultPort
                )}";
              }
            ];
            serversTransport = "${name}-transport";
          };
        };
      })
      activeEdgeServices;

    serversTransports =
      mapAttrs' (name: svc: {
        name = "${name}-transport";
        value =
          {
            serverName = "${svc.subdomain}.${cfg.domain}";
            insecureSkipVerify = false;
          }
          // optionalAttrs (cfg.edgeIngress.caCertificates != []) {
            rootCAs = map (p: "/etc/traefik/certs/${baseNameOf p}") cfg.edgeIngress.caCertificates;
          }
          // optionalAttrs cfg.edgeIngress.mtls.enable {
            certificates = [
              {
                certFile = "/run/secrets/edge_mtls_cert";
                keyFile = "/run/secrets/edge_mtls_key";
              }
            ];
          };
      })
      activeEdgeServices;
  };
}
