{
  upstreams = {
    # strategy = "strict";  # Forces sequential ordering
    groups = {
      default = [
        # QUAD9
        "https://dns.quad9.net/dns-query"
        "tcp-tls:dns.quad9.net"

        # mullvad
        "https://dns.mullvad.net/dns-query"
        "tcp-tls:dns.mullvad.net"

        # cloudflare
        "https://cloudflare-dns.com/dns-query"
        "tcp-tls:one.one.one.one"

        # nextdns
        "https://dns.nextdns.io"
        "tcp-tls:dns.nextdns.io"
      ];

      # family = [
      #   # mullvad
      #   "https://family.dns.mullvad.net/dns-query"
      #   # "https://all.dns.mullvad.net/dns-query"
      #   "tcp-tls:family.dns.mullvad.net"
      #   # "tcp-tls:all.dns.mullvad.net"

      #   # cloudflare
      #   "https://family.cloudflare-dns.com/dns-query"
      #   "tcp-tls:family.cloudflare-dns.com"

      #   # adguard
      #   "https://family.adguard-dns.com/dns-query"
      #   "tcp-tls:family.adguard-dns.com"
      # ];

      # security = [
      #   # QUAD9
      #   "https://dns.quad9.net/dns-query"
      #   "tcp-tls:dns.quad9.net"

      #   # mullvad (includes ad and malware protection)
      #   "https://base.dns.mullvad.net/dns-query"
      #   "tcp-tls:base.dns.mullvad.net"

      #   # cloudflare
      #   "https://security.cloudflare-dns.com/dns-query"
      #   "tcp-tls:security.cloudflare-dns.com"

      #   # adguard (includes ad and malware protection)
      #   "https://dns.adguard-dns.com/dns-query"
      #   "tcp-tls:dns.adguard-dns.com"
      # ];

      # ads = [
      #   # mullvad
      #   "https://adblock.dns.mullvad.net/dns-query"
      #   "tcp-tls:adblock.dns.mullvad.net"

      #   # adguard
      #   "https://dns.adguard-dns.com/dns-query"
      #   "tcp-tls:dns.adguard-dns.com"
      # ];

      # udp = [
      #   # QUAD9
      #   "9.9.9.9"
      #   # "2620:fe::fe"

      #   # mullvad
      #   "194.242.2.2"
      #   # "2a07:e340::2"

      #   # cloudflare
      #   "1.1.1.1"
      #   # "2606:4700:4700::1111"

      #   # nextdns
      #   "45.90.28.0"
      #   # "2a07:a8c0::"
      # ];
    };
  };

  bootstrapDns = [
    "9.9.9.9"
    "1.1.1.1"
  ];

  blocking = {
    denylists = {
      ads = [
        "https://raw.githubusercontent.com/StevenBlack/hosts/master/hosts"
        "https://raw.githubusercontent.com/hagezi/dns-blocklists/main/wildcard/pro.txt"
      ];
    };
    clientGroupsBlock = {
      default = ["ads"];
    };
  };

  ports = {
    dns = 53;
    http = 4000;
  };

  log = {
    level = "info";
    format = "text";
    timestamp = true;
    privacy = false;
  };

  queryLog = {
    type = "csv";
    target = "/config/logs"; # persistent across rebuilds/reboots
    logRetentionDays = 14;
    fields = [
      "clientIP"
      "question"
      "responseReason"
      "duration"
    ];
    ignore = {
      sudn = true;
    };
  };
}
