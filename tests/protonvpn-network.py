"""Run with the protonvpn-network service's Python and GI_TYPELIB_PATH."""

import sys
from pathlib import Path
from unittest.mock import Mock, patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "users/profiles"))
import protonvpn_network as policy

NM = policy.NM
wifi = Mock(spec=NM.DeviceWifi)
wifi.get_state.return_value = NM.DeviceState.ACTIVATED
ssid = wifi.get_active_access_point.return_value.get_ssid.return_value
ssid.get_data.return_value = b"Toaletthund"
wired = Mock(spec=NM.Device)
wired.get_state.return_value = NM.DeviceState.ACTIVATED
wired.get_device_type.return_value = NM.DeviceType.ETHERNET
client = Mock()
controller = Mock(user_logged_in=True, network_policy_timer=None, connection_disconnected=False)

with patch.object(NM.Client, "new", return_value=client), patch.object(
    policy.GLib, "timeout_add_seconds"
) as timer:
    client.get_devices.return_value = [wifi]
    policy.watch_vpn(controller)
    check = timer.call_args.args[1]
    client.get_devices.return_value = []
    check()
    client.get_devices.return_value = [wifi]
    check()
    controller.disconnect.assert_not_called()  # Manual home VPN survives a Wi-Fi drop.
    client.get_devices.return_value = [wifi, wired]
    check()
    controller.connect_to_fastest_server.assert_not_called()  # Preserve server choice.
    client.get_devices.return_value = [wifi]
    check()
    check()
    controller.disconnect.assert_called_once()
    controller.connection_disconnected = True
    ssid.get_data.return_value = b"Cafe"
    check()
    check()
    controller.connect_to_fastest_server.assert_called_once()
