# OpenObserve Auto-Provisioning

This directory contains the configuration files and scripts required to automatically provision OpenObserve upon startup.

## How it Works

The provisioning is handled by a oneshot Quadlet container (`openobserve-config-provisioner`) that starts immediately after the main `openobserve` container. 

The provisioner consumes a set of JSON files provided through Nix module options and uses the OpenObserve HTTP APIs to apply them. It is **idempotent** and handles gracefully updating existing resources:

- **Dashboards**: Matched by their `title`. If a dashboard with the same title exists, it compares hashes and updates it if the JSON has changed.
- **Alert Templates**: Matched by `name`. Upserted via `POST /api/{org}/alerts/templates` (create) or `PUT /api/{org}/alerts/templates/{name}` (update).
- **Alert Destinations**: Matched by `name`. Upserted via `POST` or `PUT` endpoints.
- **Alerts**: Matched by `name` across the organization. Discovered via the `/api/v2/{org}/alerts` endpoint. Upserted via `POST` or `PUT /api/v2/{org}/alerts/{alert_id}`.

## Order of Operations

To satisfy OpenObserve's dependency requirements, the provisioning script strictly applies resources in the following order:

1. **Alert Templates** (Destinations rely on templates)
2. **Alert Destinations** (Alerts rely on destinations)
3. **Alerts** (Alerts rely on streams being active)
4. **Dashboards**

## Adding or Modifying Configurations

All configurations are defined as JSON files in this directory and injected via `default.nix`.

To add a new dashboard, alert, template, or destination:
1. Export the configuration as JSON from the OpenObserve UI, or write it by hand.
2. Save the `.json` file in this `provision/` directory.
3. Update the corresponding option list in `default.nix` (e.g., `cfg.openobserveAlerts`).
4. Rebuild the system (`nixos-rebuild switch`). The provisioner container will restart and automatically apply the changes.

### JSON File Requirements

- **Dashboards**: Exported directly from OpenObserve.
- **Alert Templates**: Must include `name`, `type` (e.g. `http`), `title`, and `body`.
- **Alert Destinations**: Must include `name`, `type`, `url`, `method`, and the template reference.
- **Alerts**: Must match the OpenObserve v2 API format (nested `conditions` list, full `trigger_condition`).

## Debugging

If a configuration fails to provision, you can check the logs of the provisioner container:
```bash
journalctl --user -u openobserve-config-provisioner.service -f
```
On failure, the script will output the HTTP status code and up to 500 characters of the JSON response body returned by the OpenObserve API to help diagnose formatting or validation errors.

## References

- **OpenObserve Documentation**: https://openobserve.ai/docs/
- **OpenObserve API**: https://openobserve.ai/docs/api/
- **Dashboard Management**: https://openobserve.ai/docs/user-guide/dashboards/
- **GitHub Repository**: https://github.com/openobserve/openobserve