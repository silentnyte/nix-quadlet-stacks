{
  lib,
  systemInfo,
  ...
}: let
  hagezi = "https://hagezi-mirror.dnsbunker.org/wildcard";
  # StevenBlack = "https://raw.githubusercontent.com/StevenBlack/hosts/master";

  # Multiline string so Blocky parses as inline text rather than a local file path
  dohCanaries = ''
    # Firefox DoH opt-out canary (expects NXDOMAIN)
    use-application-dns.net
  '';

  gateway = systemInfo.gateway or null;
  ipv4Prefix = systemInfo.ipv4Prefix or null;
  # Derive "<b.a>.in-addr.arpa" from systemInfo.ipv4Prefix so private octets stay in nix-private
  reverseIpv4Zone =
    if ipv4Prefix != null
    then "${lib.concatStringsSep "." (lib.reverseList (lib.splitString "." ipv4Prefix))}.in-addr.arpa"
    else null;

  securityUpstreams = [
    "https://dns.quad9.net/dns-query"
    "tcp-tls:dns.quad9.net"
    "https://security.cloudflare-dns.com/dns-query"
    "tcp-tls:security.cloudflare-dns.com"
  ];
  # familyUpstreams enables safe search and YouTube Restricted Mode (mixed-content sites like reddit.com will inconsistently resolve)
  # familyUpstreams = [
  #   "https://family.adguard-dns.com/dns-query"
  #   "tcp-tls:family.adguard-dns.com"
  #   "https://doh.cleanbrowsing.org/doh/family-filter/"
  #   "tcp-tls:family-filter-dns.cleanbrowsing.org"
  # ];
  #
  # adultUpstreams enables safe search but does NOT enable YouTube Restricted Mode
  # adultUpstreams = [
  #   "https://family.cloudflare-dns.com/dns-query"
  #   "tcp-tls:family.cloudflare-dns.com"
  #   "https://doh.cleanbrowsing.org/doh/adult-filter/"
  #   "tcp-tls:adult-filter-dns.cleanbrowsing.org"
  # ];
  #
  # adguardUpstreams = [
  #   "https://dns.adguard-dns.com/dns-query"
  #   "tcp-tls:dns.adguard-dns.com"
  # ];
  #
  # nextdnsUpstreams = [
  #   "https://dns.nextdns.io/<ID>"
  #   "tcp-tls:<ID>.dns.nextdns.io"
  # ];
in
  {
    upstreams = {
      # strategy = "strict";  # Forces sequential ordering
      groups =
        {
          default = securityUpstreams;
        }
        # // lib.optionalAttrs ((systemInfo.iotSubnet or null) != null) {
        #   "${systemInfo.iotSubnet}.0/24" = familyUpstreams;
        # }
        ;
    };

    connectIPVersion = "v4";

    # Bootstrap resolvers used only to resolve upstream hostnames & blocklist URLs (NOT a per-upstream IP map).
    # Keep 2 fast, unfiltered resolvers active so filtered resolvers never block blocklist downloads.
    bootstrapDns = [
      {
        upstream = "https://dns.quad9.net/dns-query";
        ips = ["9.9.9.9" "149.112.112.112"];
      }
      {
        upstream = "https://one.one.one.one/dns-query";
        ips = ["1.1.1.1" "1.0.0.1"];
      }
    ];

    blocking = {
      # Return NXDOMAIN so Apple iCloud Private Relay & Firefox DoH canaries opt out cleanly without 0.0.0.0 timeouts
      blockType = "nxDomain";

      denylists = {
        # https://hagezi-mirror.dnsbunker.org/dlg.html
        ads = [
          "${hagezi}/pro.txt"
          # "${StevenBlack}/hosts"
        ];

        telemetry = [
          "${hagezi}/native.apple.txt"
          "${hagezi}/native.samsung.txt"
          "${hagezi}/native.tiktok.txt"
          "${hagezi}/native.winoffice.txt"
        ];

        security = [
          "${hagezi}/tif.txt"
        ];

        doh = [
          "${hagezi}/doh.txt"
          dohCanaries
        ];

        # Superset of doh.txt that also blocks *.tailscale.com and VPNs; assign per-VLAN, not in default
        vpn-bypass = [
          "${hagezi}/doh-vpn-proxy-bypass.txt"
          dohCanaries
        ];

        nsfw = [
          "${hagezi}/nsfw.txt"
          # "https://blocklistproject.github.io/Lists/porn.txt"
        ];

        gambling = [
          "${hagezi}/gambling.txt"
        ];

        iot = [
          "${hagezi}/native.amazon.txt"
          "${hagezi}/native.roku.txt"
          "${hagezi}/native.vivo.txt"
        ];

        piracy = [
          "${hagezi}/anti.piracy.txt"
        ];

        nosafesearch = [
          "${hagezi}/nosafesearch.txt"
        ];

        dyndns = [
          "${hagezi}/dyndns.txt"
        ];

        # Optional: social media reinforcement paired with UCG App Blocking
        social = [
          "${hagezi}/social.txt"
          # "${StevenBlack}/alternates/social-only/hosts"
        ];

        # External file mounted via stack-files so manual blocks can be live-reloaded via POST /api/lists/refresh
        custom = ["/config/denylist.txt"];
      };

      # External file mounted via stack-files so edits can be live-reloaded via POST /api/lists/refresh without restarting Blocky.
      allowlists = {
        ads = ["/config/allowlist.txt"];
        iot = ["/config/allowlist.txt"];
        telemetry = ["/config/allowlist.txt"];
      };

      clientGroupsBlock =
        {
          default = ["ads" "telemetry" "security" "doh" "nsfw" "gambling" "custom"];
        }
        // lib.optionalAttrs ((systemInfo.iotSubnet or null) != null) {
          # Per-client / per-subnet blocklist overrides (independent of upstreams.groups; use [] to disable blocking)
          "${systemInfo.iotSubnet}.0/24" = ["ads" "telemetry" "security" "vpn-bypass" "nsfw" "gambling" "iot" "nosafesearch" "social" "custom"];
        };
    };

    customDNS = {
      customTTL = "1h";
      filterUnmappedTypes = true;
      # Force SafeSearch (global across all clients; Google ccTLDs need their own entries if used)
      #     zone = ''
      #       google.com. 3600 CNAME forcesafesearch.google.com.
      #       www.google.com. 3600 CNAME forcesafesearch.google.com.
      #
      #       bing.com. 3600 CNAME strict.bing.com.
      #       www.bing.com. 3600 CNAME strict.bing.com.
      #
      #       duckduckgo.com. 3600 CNAME safe.duckduckgo.com.
      #       www.duckduckgo.com. 3600 CNAME safe.duckduckgo.com.
      #
      #       youtube.com. 3600 CNAME restrictmoderate.youtube.com.
      #       www.youtube.com. 3600 CNAME restrictmoderate.youtube.com.
      #       m.youtube.com. 3600 CNAME restrictmoderate.youtube.com.
      #       youtubei.googleapis.com. 3600 CNAME restrictmoderate.youtube.com.
      #       youtube.googleapis.com. 3600 CNAME restrictmoderate.youtube.com.
      #       www.youtube-nocookie.com. 3600 CNAME restrictmoderate.youtube.com.
      #     '';
    };

    ports = {
      dns = 53;
      http = 4000;
    };

    log = {
      level = "warn";
      format = "text";
      timestamp = true;
      privacy = false;
    };

    queryLog = {
      type = "csv";
      target = "/config/logs"; # persistent across rebuilds/reboots
      logRetentionDays = 14;
      ignore = {
        sudn = true;
      };
    };
  }
  // lib.optionalAttrs (gateway != null) {
    clientLookup.upstream = gateway;
  }
  // lib.optionalAttrs (gateway != null && reverseIpv4Zone != null) {
    conditional.mapping = {
      "${reverseIpv4Zone}" = gateway;
    };
  }
