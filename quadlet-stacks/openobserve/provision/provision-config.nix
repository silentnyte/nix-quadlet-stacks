# Nix expression to create the configuration provisioning package
{
  pkgs,
  dashboards ? [],
  alertTemplates ? [],
  alertDestinations ? [],
  alerts ? [],
  url ? "http://openobserve:5080",
  organization ? "default",
}: let
  # Read the provisioning script content
  provisionScriptContent = builtins.readFile ./provision-config.sh;
in
  pkgs.runCommand "openobserve-config-provisioning" {} ''
        mkdir -p $out/bin
        mkdir -p $out/dashboards
        mkdir -p $out/alert-templates
        mkdir -p $out/alert-destinations

        # Copy dashboard files
        ${pkgs.lib.concatMapStringsSep "\n" (f: ''
        cp ${f} $out/dashboards/$(basename ${f})
      '')
      dashboards}

        # Copy alert template files
        ${pkgs.lib.concatMapStringsSep "\n" (f: ''
        cp ${f} $out/alert-templates/$(basename ${f})
      '')
      alertTemplates}

        # Copy alert destination files
        ${pkgs.lib.concatMapStringsSep "\n" (f: ''
        cp ${f} $out/alert-destinations/$(basename ${f})
      '')
      alertDestinations}

        # Copy alert files
        mkdir -p $out/alerts
        ${pkgs.lib.concatMapStringsSep "\n" (f: ''
        cp ${f} $out/alerts/$(basename ${f})
      '')
      alerts}

        # Create the wrapper script preamble
        cat > $out/bin/run-provisioning <<EOF
    #!/bin/sh
    # Self-contained OpenObserve configuration provisioning script

    export OPENOBSERVE_URL="${url}"
    export OPENOBSERVE_ORG="${organization}"
    # Point to the mounted provisioning directories
    export DASHBOARDS_DIR="/provisioning/dashboards"
    export ALERT_TEMPLATES_DIR="/provisioning/alert-templates"
    export ALERT_DESTINATIONS_DIR="/provisioning/alert-destinations"
    export ALERTS_DIR="/provisioning/alerts"

    # Inline the provisioning script
    EOF

        # Configure the script content to be appended securely
        # usage of quoted heredoc 'SCRIPT_CONTENT' prevents variables inside the script
        # from being expanded by the builder shell
        cat >> $out/bin/run-provisioning << 'SCRIPT_CONTENT'
    ${provisionScriptContent}
    SCRIPT_CONTENT

        chmod +x $out/bin/run-provisioning
  ''
