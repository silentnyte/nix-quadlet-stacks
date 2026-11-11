# <https://www.home-assistant.io/integrations/default_config/>
{
  # default_config = {};
  assist_pipeline = {};
  # bluetooth = {};
  cloud = {};
  conversation = {};
  # dhcp = {};
  energy = {};
  go2rtc = {};
  history = {};
  homeassistant_alerts = {};
  logbook = {};
  media_source = {};
  mobile_app = {};
  my = {};
  ssdp = {};
  stream = {};
  sun = {};
  usage_prediction = {};
  usb = {};
  webhook = {};
  zeroconf = {};

  # Optimize recorder to prevent eMMC/NVMe wear
  recorder = {
    commit_interval = 30; # Batch DB writes to every 30 seconds
    purge_keep_days = 7;
    exclude = {
      domains = ["updater"];
      entity_globs = ["sensor.*_linkquality" "sensor.*_rssi"];
    };
  };
}
