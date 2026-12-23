{
  lib,
  appCfg,
  stackCommon,
  ...
}: {
  auth_enabled = false;
  analytics = {
    reporting_enabled = false;
  };
  server = {
    http_listen_port = lib.toInt appCfg.meta.port;
    grpc_listen_port = 9096;
    http_server_read_timeout = "600s";
    http_server_write_timeout = "600s";
    grpc_server_max_recv_msg_size = 104857600;
    grpc_server_max_send_msg_size = 104857600;
    log_level = "warn";
  };
  frontend = {
    grpc_client_config = {
      max_recv_msg_size = 104857600;
      max_send_msg_size = 104857600;
    };
  };
  common = {
    path_prefix = "/loki";
    storage = {
      filesystem = {
        chunks_directory = "/loki/chunks";
        rules_directory = "/loki/rules";
      };
    };
    replication_factor = 1;
    ring = {
      instance_addr = "127.0.0.1";
      kvstore = {store = "inmemory";};
    };
  };
  query_range = {
    results_cache = {
      cache = {
        embedded_cache = {
          enabled = true;
          max_size_mb = 100;
        };
      };
    };
  };
  querier = {max_concurrent = 16;};
  query_scheduler = {max_outstanding_requests_per_tenant = 256;};
  schema_config = {
    configs = [
      {
        from = "2024-11-04";
        store = "tsdb";
        object_store = "filesystem";
        schema = "v13";
        index = {
          prefix = "index_";
          period = "24h";
        };
      }
    ];
  };
  ruler = lib.optionalAttrs (stackCommon.alertmanagerUrl != null) {
    alertmanager_url = stackCommon.alertmanagerUrl;
    enable_alertmanager_v2 = true;
    enable_api = true;
    evaluation_interval = "1m";
    poll_interval = "1m";
    rule_path = "/loki/rules-temp";
    storage = {
      type = "local";
      local = {
        directory = "/etc/loki/rules";
      };
    };
    ring = {
      kvstore = {store = "inmemory";};
    };
  };
  compactor = {
    working_directory = "/loki/retention";
    delete_request_store = "filesystem";
    compaction_interval = "10m";
    retention_enabled = true;
    retention_delete_delay = "2h";
    retention_delete_worker_count = 150;
  };
  limits_config = {
    retention_period = "14d";
    max_query_series = 100000;
    allow_structured_metadata = true;
    volume_enabled = true;
    # Accommodate 4h Alloy journal backfills on cold start without rate-limit errors
    ingestion_rate_mb = 16;
    ingestion_burst_size_mb = 32;
  };
}
