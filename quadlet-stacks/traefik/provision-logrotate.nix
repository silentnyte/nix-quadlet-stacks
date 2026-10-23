{
  pkgs,
  dataDir,
}:
pkgs.writeShellApplication {
  name = "traefik-logrotate";
  runtimeInputs = [pkgs.podman pkgs.coreutils pkgs.findutils];
  text = ''
    LOG_DIR="${dataDir}/logs"
    LOG_FILE="$LOG_DIR/access.log"

    if [ -f "$LOG_FILE" ] && [ -s "$LOG_FILE" ]; then
      DATE=$(date +%Y%m%d-%H%M%S)
      mv "$LOG_FILE" "$LOG_DIR/access-$DATE.log"
      podman kill -s USR1 traefik 2>/dev/null || true
      find "$LOG_DIR" -name "access-*.log" -type f -mtime +7 -delete
    fi
  '';
}
