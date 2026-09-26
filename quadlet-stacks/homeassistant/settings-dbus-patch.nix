{
  pkgs,
  configDir,
}: [
  "${pkgs.writeText "dbus-patch-init.py" ''
    """Patch to allow DBus connections from inside rootless user namespace."""
    from __future__ import annotations
    import logging
    import dbus_fast.auth
    from homeassistant.core import HomeAssistant
    from homeassistant.helpers.typing import ConfigType

    _LOGGER = logging.getLogger(__name__)

    # Monkey patch AuthExternal._authentication_start to omit UID during SASL handshake
    try:
        _orig_auth_start = dbus_fast.auth.AuthExternal._authentication_start

        def _patched_authentication_start(self, negotiate_unix_fd: bool = False) -> str:
            if hasattr(dbus_fast.auth, "UID_NOT_SPECIFIED"):
                self.uid = dbus_fast.auth.UID_NOT_SPECIFIED
            else:
                self.uid = None
            return _orig_auth_start(self, negotiate_unix_fd)

        dbus_fast.auth.AuthExternal._authentication_start = _patched_authentication_start
        _LOGGER.info("dbus_userns_patch: monkey-patched dbus_fast.auth.AuthExternal._authentication_start")
    except Exception as err:
        _LOGGER.error("dbus_userns_patch: failed to monkey-patch dbus_fast.auth: %s", err)

    async def async_setup(hass: HomeAssistant, config: ConfigType) -> bool:
        # Schedule a reload of any bluetooth entries so they re-connect using the patched auth
        for entry in hass.config_entries.async_entries("bluetooth"):
            hass.config_entries.async_schedule_reload(entry.entry_id)
        return True
  ''}:${configDir}/custom_components/dbus_userns_patch/__init__.py:0644"

  "${pkgs.writeText "dbus-patch-manifest.json" ''
    {
      "domain": "dbus_userns_patch",
      "name": "DBus User Namespace Patch",
      "version": "1.0.0",
      "integration_type": "system"
    }
  ''}:${configDir}/custom_components/dbus_userns_patch/manifest.json:0644"
]
