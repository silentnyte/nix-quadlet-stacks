{
  lib,
  cfg,
  ...
}:
with lib; let
  activeEdgeServices = filterAttrs (_name: svc: svc.mode != "blocked") cfg.edgeIngress.services;
in {
  http = {
    routers =
      mapAttrs' (name: svc: {
        name = "${name}-edge";
        value = {
          rule = "Host(`${svc.subdomain}.${cfg.domain}`)";
          service = "${name}-edge";
          entryPoints = [
            "websecure"
            "websecure-internal"
          ];
          middlewares =
            if svc.mode == "public"
            then ["public-chain@file"]
            else ["private-chain@file"];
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
                url = "${svc.scheme}://${cfg.edgeIngress.nodeAddresses.${svc.node}}:${toString svc.port}";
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
        value = {
          serverName = "${svc.subdomain}.${cfg.domain}";
          insecureSkipVerify = true;
        };
      })
      activeEdgeServices;
  };
}
