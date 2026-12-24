{
  stack,
  cfg,
  nixCacheDir,
  nixBinaryCacheDir,
  hasPrimaryConnection,
}: {
  log = {
    level = "info";
    job_level = "info";
  };

  runner = {
    file = ".runner";
    capacity = 1;
    timeout = "3h";
    shutdown_timeout = "30m";
    insecure = false;
    fetch_timeout = "30s";
    fetch_interval = "2s";
    report_interval = "1s";
    # Fully qualified registry URLs avoid non-interactive short-name failures in Podman
    labels = [
      "docker:docker://docker.io/library/node:22-bookworm"
      "nix-latest:docker://ghcr.io/joschi/forgejo-nix:latest"
    ];
  };

  cache = {
    # Disabled by default because job containers run on separate per-job networks and cannot
    # reach an ephemeral cache proxy port unless cache.host/port and container.network match
    enabled = false;
    dir = "/data/.cache/actcache";
  };

  container = {
    network = "";
    enable_ipv6 = false;
    privileged = false;
    # Persist Nix fetcher/eval cache (ghcr.io/joschi/forgejo-nix sets HOME=/) and local file:// binary cache
    options = "--volume ${nixCacheDir}:/.cache/nix:rw --volume ${nixBinaryCacheDir}:/nix-cache:rw";
    valid_volumes = [
      nixCacheDir
      nixBinaryCacheDir
    ];
    # Keep "-" so daemon reads DOCKER_HOST without mounting the host socket into job containers
    docker_host = "-";
    force_pull = false;
    force_rebuild = false;
  };

  server =
    if hasPrimaryConnection
    then {
      connections.${stack} = {
        url = cfg.instanceUrl;
        # Upstream config supports token_url but not uuid_url; rendered at startup via gomplate
        uuid = "[[ file.Read `" + (toString cfg.uuid) + "` | strings.TrimSpace ]]";
        token_url = "file:/run/secrets/runner_token";
      };
    }
    else {
      connections = {};
    };
}
