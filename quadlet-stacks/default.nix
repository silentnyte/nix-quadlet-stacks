{
  imports = [
    # Core Stack Infrastructure & Extensions
    ./stack-common.nix
    ./stack-defaults.nix
    ./stack-files.nix
    ./stack-secrets.nix
    ./stack-sockets.nix
    ./alloy/alloy-ext.nix
    ./authelia/authelia-ext.nix
    ./backup-ext.nix
    ./dynacat/dynacat-ext.nix
    ./gatus/gatus-ext.nix
    ./homepage/homepage-ext.nix
    ./socket-proxy/socket-proxy-ext.nix
    ./traefik/traefik-ext.nix

    # Stack Modules
    ./actualbudget
    ./alertmanager
    ./alloy
    ./authelia
    ./blocky
    ./crowdsec
    ./dynacat
    ./esphome
    ./forgejo
    ./forgejo-runner
    ./frpc # NOTE: Unused stack
    ./frps # NOTE: Unused stack
    ./gatus
    ./grafana
    ./headscale
    ./homeassistant
    ./homepage
    ./immich
    ./jellyfin
    ./llama-cpp
    ./lldap
    ./loki
    ./maddy # NOTE: Unused stack
    ./matter-server
    ./mosquitto
    ./n8n
    ./navidrome # NOTE: Unused stack
    ./node-red
    ./ntfy
    ./ollama
    ./openobserve # NOTE: Unused stack
    ./otelcol-contrib # NOTE: Unused stack
    ./pangolin # NOTE: Unused stack
    ./pangolin-cli # NOTE: Unused stack
    ./pangolin-newt # NOTE: Unused stack
    ./paperless
    ./podman-exporter
    ./prometheus
    ./socket-proxy
    ./syncstorage-rs
    ./test # NOTE: Unused stack
    ./traefik
    ./vaultwarden
    ./wireguard # NOTE: Unused stack
    ./zigbee2mqtt
    ./zwave-js-ui
  ];
}
